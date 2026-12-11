"""XWTool deployment transport. JSON in/out; no embedded server credentials."""
import asyncio
import base64
from contextlib import contextmanager, nullcontext, ExitStack
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request
import uuid
import zipfile


# Only these fixed event names and numeric counters may cross the progress channel.
STAGES = {'prepare', 'baseline', 'pack', 'send', 'unpack', 'backup', 'validate',
          'install', 'verify', 'public', 'plans', 'inventory', 'bridgeInstall', 'restart', 'health'}
report_progress = False


def progress(stage, completed=None, total=None, unit=None):
    if not report_progress or stage not in STAGES:
        return
    event = {'stage': stage}
    if (type(completed) is int and type(total) is int and 0 <= completed <= total
            and total > 0 and unit in ('bytes', 'files')):
        event.update(completed=completed, total=total, unit=unit)
    print(json.dumps({'progress': event}), flush=True)


def counted(stage, items):
    total = len(items)
    progress(stage, 0, total, 'files')
    for index, item in enumerate(items, 1):
        yield item
        if index == total or index % max(1, (total + 99) // 100) == 0:
            progress(stage, index, total, 'files')


def digest(data):
    return hashlib.sha256(data).hexdigest()


def check_exit(argv, code, stderr):
    if code:
        if Path(argv[0]).name == 'ssh':
            error = stderr.lower()
            if b'permission denied' in error and code == 255:
                raise ValueError('SSH 认证失败，请检查账号、认证方式及密码或密钥')
            if b'not in the sudoers' in error or b'not allowed' in error:
                raise ValueError('SSH 已连接，但该账号未获准执行此 sudo 操作')
            if b'tty' in error or b'a terminal is required' in error:
                raise ValueError('SSH 已连接，但 sudo 策略要求交互式终端，不能非交互部署')
            if b'incorrect password' in error or b'sorry, try again' in error:
                raise ValueError('SSH 已连接，但 sudo 密码验证失败')
            if b'sudo:' in error and b'password' in error:
                raise ValueError('SSH 已连接，切换 root 需要 sudo 密码；请填写该服务器的 sudo 密码')
        # Do not print remote configuration, command output or private paths.
        raise ValueError(f'{Path(argv[0]).name} failed ({code}); '
                         'check permissions, connectivity and server prerequisites')


def run(argv, cwd=None, data=None, timeout=120, env=None):
    result = subprocess.run(argv, cwd=cwd, input=data, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, timeout=timeout, env=env)
    check_exit(argv, result.returncode, result.stderr)
    return result.stdout


def absolute(value):
    p = PurePosixPath(value)
    if not value or not p.is_absolute() or '..' in p.parts or str(p) == '/':
        raise ValueError('Expected explicit absolute non-root server path')
    return str(p)


def relative(value):
    p = PurePosixPath(value)
    if not value or p.is_absolute() or '..' in p.parts or str(p) == '.':
        raise ValueError('Expected a relative path without traversal')
    return str(p)


def https(value):
    from urllib.parse import urlsplit
    url = urlsplit(value)
    if url.scheme != 'https' or not url.hostname or url.username or url.password or url.fragment:
        raise ValueError('Expected a public HTTPS URL without embedded credentials')
    return value


def fetch(url, limit=32 * 1024 * 1024):
    request = urllib.request.Request(https(url), headers={'Accept-Encoding': 'identity'})
    with urllib.request.urlopen(request, timeout=35) as response:
        https(response.url)
        data = response.read(limit + 1)
        if len(data) > limit:
            raise ValueError('HTTP response exceeds size limit')
        return data


def ssh_args(config):
    host, user = config.get('host', ''), config.get('user', '')
    if not re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9.:-]*', host):
        raise ValueError('Invalid SSH host')
    if not re.fullmatch(r'[a-zA-Z0-9_][a-zA-Z0-9_.-]*', user):
        raise ValueError('Invalid SSH user')
    port = int(config.get('port', 22))
    if not 1 <= port <= 65535:
        raise ValueError('Invalid SSH port')
    mode = config.get('authMode', 'key')
    if mode not in ('key', 'password'):
        raise ValueError('Unknown SSH authMode')
    args = ['/usr/bin/ssh', '-T', '-o', 'BatchMode=' + ('no' if mode == 'password' else 'yes'), '-o', 'ConnectTimeout=15',
            '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=3',
            '-p', str(port)]
    strict = config.get('verifyHostKey', False)
    args += ['-o', 'StrictHostKeyChecking=' + ('yes' if strict else 'no')]
    if strict:
        if config.get('knownHostsFile'):
            args += ['-o', 'UserKnownHostsFile=' + str(Path(config['knownHostsFile']).expanduser())]
    else:
        args += ['-o', 'UserKnownHostsFile=/dev/null', '-o', 'GlobalKnownHostsFile=/dev/null']
    if mode == 'password':
        args += ['-o', 'PreferredAuthentications=password', '-o', 'PasswordAuthentication=yes',
                 '-o', 'NumberOfPasswordPrompts=1', '-o', 'ControlPath=none']
    elif config.get('identityFile'):
        args += ['-i', str(Path(config['identityFile']).expanduser()), '-o', 'IdentitiesOnly=yes']
    return args + ['--', f'{user}@{host}']


@contextmanager
def password_askpass(password):
    if not isinstance(password, str) or not password or any(c in password for c in ('\n', '\r', '\0')):
        raise ValueError('请输入有效的 SSH 登录密码（不能含换行或 NUL）')
    with tempfile.TemporaryDirectory(prefix='xw-ssh-') as folder:
        fifo = Path(folder) / 'reply'
        helper = Path(folder) / 'askpass'
        os.mkfifo(fifo, 0o600)
        # Only the helper code is on disk. The one-use reply stays in the kernel pipe.
        helper.write_text('#!' + sys.executable + ' -I\n' +
                          'import os, sys\n'
                          'if os.getenv("SSH_ASKPASS_PROMPT") or not sys.argv[-1].lower().rstrip().endswith("password:"): sys.exit(1)\n'
                          'fd = os.open(os.path.join(os.path.dirname(__file__), "reply"), os.O_RDONLY | os.O_NONBLOCK)\n'
                          'reply = os.read(fd, 65536)\n'
                          'if not reply: sys.exit(1)\n'
                          'sys.stdout.buffer.write(reply)\n')
        helper.chmod(0o700)
        fd = os.open(fifo, os.O_RDWR | os.O_NONBLOCK)
        try:
            reply = password.encode() + b'\n'
            if len(reply) > os.fpathconf(fd, 'PC_PIPE_BUF'):
                raise ValueError('SSH 登录密码过长')
            os.write(fd, reply)
            yield dict(os.environ, SSH_ASKPASS=str(helper), SSH_ASKPASS_REQUIRE='force', DISPLAY='xwtool')
        finally:
            os.close(fd)


async def run_sudo(args, command, data, password, env, *, use_sudo=True, stream=False, upload=False):
    if use_sudo and (not isinstance(password, str) or any(c in password for c in ('\n', '\r', '\0'))):
        raise ValueError('sudo 密码不能包含换行或 NUL')
    tag = uuid.uuid4().hex
    prompt, ready = 'XW-AUTH-' + tag, 'XW-READY-' + tag
    # stdin is shared by sudo and the worker. Wait for the actual consumer before
    # sending either secret or JSON, including when sudo is cached or NOPASSWD.
    worker_cmd = "printf '\\n%s\\n' " + ready + ' >&2; exec ' + command
    remote_cmd = ('LC_ALL=C sudo -S -p ' + shlex.quote('\n' + prompt + '\n') +
                  ' su - root -c ' + shlex.quote(worker_cmd))
    proc = await asyncio.create_subprocess_exec(
        *args, remote_cmd if use_sudo else command, env=env, limit=8 * 1024 * 1024, stdin=asyncio.subprocess.PIPE,
        stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
    diagnostics = bytearray()

    async def handshake():
        replied = False
        while line := await proc.stderr.readline():
            marker = line.rstrip(b'\r\n')
            if marker == ready.encode():
                return True
            if marker == prompt.encode():
                if replied:
                    raise ValueError('SSH 已连接，但 sudo 密码验证失败；未再次尝试')
                proc.stdin.write(password.encode() + b'\n')
                await proc.stdin.drain()
                replied = True
            else:
                diagnostics.extend(line)
                del diagnostics[:-8192]
        return False

    async def exchange():
        try:
            started = not use_sudo or await asyncio.wait_for(handshake(), 60)
        except asyncio.TimeoutError:
            raise ValueError('SSH 或 sudo 认证超时，未发送部署数据') from None
        if started:
            chunk = 256 * 1024
            if upload:
                progress('send', 0, len(data), 'bytes')
            for offset in range(0, len(data), chunk):
                end = min(offset + chunk, len(data))
                proc.stdin.write(memoryview(data)[offset:end])
                await proc.stdin.drain()
                if upload and (end == len(data) or end % (4 * chunk) == 0):
                    progress('send', end, len(data), 'bytes')
        proc.stdin.close()
        return await proc.stderr.read()

    async def read_output():
        if not stream:
            return await proc.stdout.read()
        final = b''
        async for line in proc.stdout:
            try:
                record = json.loads(line)
            except (ValueError, UnicodeError):
                continue
            if not isinstance(record, dict):
                continue
            if 'ok' in record:
                final = line
            elif isinstance(record.get('progress'), dict):
                event = record['progress']
                progress(event.get('stage'), event.get('completed'), event.get('total'), event.get('unit'))
        return final

    try:
        raw, tail, code = await asyncio.wait_for(
            asyncio.gather(read_output(), exchange(), proc.wait()), 900)
        check_exit(args, code, diagnostics + tail)
        return raw
    finally:
        if proc.returncode is None:
            try:
                proc.kill()
            except ProcessLookupError:
                pass
            await proc.wait()


class Remote:
    def __init__(self, config, password=None, sudo_password=None):
        self.args = ssh_args(config)
        self.root_login = config.get('rootLogin', True)
        self.password_mode = config.get('authMode') == 'password'
        self.password = password
        self.sudo_password = sudo_password or (password if self.password_mode else None)

    def call(self, operation, **values):
        # Same audited worker code on both ends, transported without installing a service.
        source = base64.b64encode(Path(__file__).read_bytes()).decode()
        command = 'python3 -c ' + shlex.quote(
            "import base64;exec(compile(base64.b64decode('" + source + "'),'<xwtool>','exec'))") + ' --worker'
        stream = report_progress and operation in ('stage', 'static', 'bridge', 'restore', 'fullSnapshot', 'publishFull', 'upload')
        payload = json.dumps(dict(operation=operation, **({'progress': True} if stream else {}), **values)).encode()
        with (password_askpass(self.password) if self.password_mode else nullcontext(None)) as env:
            if stream:
                sudo = bool(self.root_login and self.sudo_password)
                if self.root_login and not sudo:
                    command = 'sudo -n su - root -c ' + shlex.quote(command)
                raw = asyncio.run(run_sudo(self.args, command, payload, self.sudo_password, env,
                                           use_sudo=sudo, stream=True, upload=operation in ('stage', 'bridge', 'publishFull', 'upload')))
            elif self.root_login and self.sudo_password:
                raw = asyncio.run(run_sudo(self.args, command, payload, self.sudo_password, env))
            else:
                if self.root_login:
                    command = 'sudo -n su - root -c ' + shlex.quote(command)
                raw = run(self.args + [command], data=payload, timeout=900, env=env)
        # Login-shell startup scripts may print banners before the worker response.
        result = None
        for line in reversed(raw.decode('utf-8').splitlines()):
            try:
                value = json.loads(line)
                if isinstance(value, dict) and 'ok' in value:
                    result = value
                    break
            except ValueError:
                continue
        if result is None:
            raise ValueError('SSH returned no worker response; check root login and Python installation')
        if not result.get('ok'):
            raise ValueError(result.get('error', 'Remote operation failed'))
        return result['result']


def locked(root, filename='.xwtool.lock'):
    import contextlib
    import fcntl

    @contextlib.contextmanager
    def hold():
        Path(root).mkdir(parents=True, exist_ok=True)
        with (Path(root) / filename).open('a') as handle:
            try:
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise ValueError('Another deployment is in progress')
            yield
    return hold()


def atomic(p, data, mode=0o644):
    p = Path(p)
    p.parent.mkdir(parents=True, exist_ok=True)
    temp = p.parent / ('.xwtool-' + uuid.uuid4().hex)
    try:
        with temp.open('xb') as f:
            f.write(data)
        temp.chmod(mode)
        os.replace(temp, p)
    finally:
        temp.unlink(missing_ok=True)


def safe_file(root, name):
    root = Path(absolute(root)).resolve()
    target = root / relative(name)
    if not target.resolve().is_relative_to(root):
        raise ValueError('Path escapes configured root (possibly through a symlink)')
    return target


def restart(profile, *, env=None):
    argv = profile.get('bridgeRestartArgv') or [
        'systemctl', 'restart', profile.get('bridgeService', '')]
    if not isinstance(argv, list) or not argv or any(not isinstance(a, str) or not a for a in argv):
        raise ValueError('Configure bridgeRestartArgv or bridgeService')
    run(argv, timeout=90, env=env)
    service = profile.get('bridgeService')
    if service:
        run(['systemctl', 'is-active', '--quiet', service])


def check_health(url, expected=None):
    for attempt in range(5):
        try:
            data = fetch(url, limit=2 * 1024 * 1024)
            if expected is None or digest(data) == expected:
                return True
        except Exception:
            pass
        if attempt < 4:
            time.sleep(2)
    return False


DEFAULT_PROTECTED = {'subscription-configs', 'pet365_subscribe.json', 'pet365_subscribe_prod.json',
                     'backend', 'config', 'fb', 'ip.crt'}
ENTRYPOINTS = {'index.html', 'flutter_bootstrap.js', 'flutter_service_worker.js',
               'version.json', 'build-info.json'}


def publish_order(name):
    base = name.removesuffix('.br').removesuffix('.gz')
    return (base in ENTRYPOINTS, base == 'index.html', base, name == base)


def protected_file(name, profile):
    name = name.removesuffix('.br').removesuffix('.gz')
    parts = PurePosixPath(name).parts
    return (any(part.startswith('.') for part in parts)
            or bool(re.search(r'(?i)\.(pem|key|p12|mobileprovision)$', name))
            or any(name == prefix or name.startswith(prefix.rstrip('/') + '/')
                   for prefix in DEFAULT_PROTECTED | set(profile.get('protectedPaths', []))))


FULL_PARTS = ('static.tgz', 'bridge.py')
FULL_FORMAT = 'xwtool-site-backup-v1'


def full_target(profile):
    return {key: profile[key] for key in ('environment', 'staticRoot', 'bridgeFile')}


def full_manifest(bundle, profile):
    names = [item.filename for item in bundle.infolist()]
    if sorted(names) != sorted(('manifest.json', *FULL_PARTS)) or bundle.getinfo('manifest.json').file_size > 16384:
        raise ValueError('整站备份缺少唯一的静态归档、Bridge 程序或清单')
    manifest = json.loads(bundle.read('manifest.json'))
    if (not isinstance(manifest, dict) or manifest.get('format') != FULL_FORMAT
            or manifest.get('target') != full_target(profile)):
        raise ValueError('整站备份与当前环境或部署路径不匹配')
    hashes = manifest.get('sha256')
    if (not isinstance(hashes, dict) or set(hashes) != set(FULL_PARTS)
            or any(not isinstance(h, str) or not re.fullmatch(r'[0-9a-f]{64}', h) for h in hashes.values())):
        raise ValueError('整站备份的文件校验清单无效')
    return hashes


def file_hash(path):
    sha = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(1024 * 1024), b''):
            sha.update(block)
    return sha.hexdigest()


def full_snapshot(profile, backup):
    site = Path(absolute(profile['staticRoot'])).resolve(strict=True)
    program = Path(absolute(profile['bridgeFile']))
    if (backup.resolve().is_relative_to(site) or program.is_symlink() or not program.is_file()
            or (program.resolve().is_relative_to(site) and
                not protected_file(str(program.resolve().relative_to(site)), profile))):
        raise ValueError('请核对静态目录、Bridge 程序及备份目录，三个目标必须独立')
    progress('backup')
    with tempfile.TemporaryDirectory(dir=backup.parent, prefix='.xw-full-') as tmp:
        work = Path(tmp)
        static = work / FULL_PARTS[0]
        def allowed(member):
            if protected_file(member.name, profile):
                return None
            if not member.isdir() and not member.isfile():
                raise ValueError('整站备份包含无法恢复的链接或特殊文件：' + member.name)
            return member
        with tarfile.open(static, 'w:gz') as archive:
            for path in sorted(site.iterdir()):
                archive.add(path, arcname=path.name, filter=allowed)
        with tarfile.open(static, 'r:gz') as archive:
            names = {member.name for member in archive if member.isfile()}
            if not {'index.html', 'flutter_bootstrap.js', 'version.json'} <= names:
                raise ValueError('站点缺少完整静态入口，无法创建整站备份')
        data = program.read_bytes()
        compile(data, str(program), 'exec')
        manifest = dict(format=FULL_FORMAT, target=full_target(profile),
                        sha256={'static.tgz': file_hash(static), 'bridge.py': digest(data)})
        candidate = work / 'full.zip'
        with zipfile.ZipFile(candidate, 'x') as bundle:
            bundle.write(static, 'static.tgz')
            bundle.writestr('bridge.py', data)
            bundle.writestr('manifest.json', json.dumps(manifest))
        candidate.chmod(0o600)
        with zipfile.ZipFile(candidate) as bundle:
            full_manifest(bundle, profile)
            if bundle.testzip() is not None:
                raise ValueError('整站备份写入校验失败')
        os.replace(candidate, backup)


def restore_full(profile, source, backup):
    with tempfile.TemporaryDirectory(dir=backup.parent, prefix='.xw-full-restore-') as tmp:
        work = Path(tmp)
        with zipfile.ZipFile(source) as bundle:
            hashes = full_manifest(bundle, profile)
            for name in FULL_PARTS:
                with bundle.open(name) as src, (work / name).open('xb') as dest:
                    shutil.copyfileobj(src, dest)
                if file_hash(work / name) != hashes[name]:
                    raise ValueError('整站备份校验失败：' + name)
        bridge = (work / 'bridge.py').read_bytes()
        compile(bridge, profile['bridgeFile'], 'exec')
        # Bridge replacement runs inside the static transaction, before its undo files are released.
        result = restore_static(profile, work / 'static.tgz', backup,
                                save_current=lambda: full_snapshot(profile, backup),
                                after_write=lambda: install_bridge(profile, work / 'before.py', bridge))
        return dict(result, restored=str(source), bridgeSHA256=digest(bridge))


def backup_kind(profile, entry):
    if entry.is_symlink():
        return None
    name = entry.name
    stamp = r'\d{8}-\d{6}-[0-9a-f]{8}'
    if entry.is_file():
        if re.fullmatch('full-' + stamp + r'\.zip', name):
            try:
                with zipfile.ZipFile(entry) as bundle:
                    full_manifest(bundle, profile)
            except (ValueError, zipfile.BadZipFile, KeyError):
                return None
            return 'full'
        if (re.fullmatch('static-' + stamp + r'\.tgz', name)
                or re.fullmatch(r'static-web(?:-pet365)?\.bak-[0-9][\w.-]*\.tgz', name)):
            return 'static'
        program = Path(profile.get('bridgeFile') or 'web_dev_server.py').name
        if (re.fullmatch('bridge-' + stamp + r'\.py', name)
                or re.fullmatch(re.escape(program) + r'\.bak-[0-9][\w.-]*', name)):
            return 'bridge'
    if entry.is_dir() and re.fullmatch(r'static-web\.bak-manual-[\w-]+', name):
        marker, manifest = entry / 'verified', entry / 'rollback.json'
        if (marker.is_file() and not marker.is_symlink() and manifest.is_file()
                and not manifest.is_symlink() and not (entry / 'pending').exists()):
            record = json.loads(manifest.read_bytes())
            targets = ('production',) if profile['environment'] == 'production' else ('development', 'pre')
            if (record.get('releaseTarget', 'development') in targets
                    and record.get('site') == str(Path(absolute(profile['staticRoot'])).resolve())):
                return 'static'
    return None


def backup_row(profile, path):
    kind = backup_kind(profile, path)
    if kind:
        manual = path.is_dir()
        stat = (path / 'rollback.json' if manual else path).stat()
        return dict(kind=kind, name=path.name, path=str(path),
                    modified=int(stat.st_mtime), bytes=None if manual else stat.st_size,
                    revision=f'{stat.st_ino}-{stat.st_ctime_ns}-{stat.st_size}')


def inventory(profile):
    root = Path(absolute(profile['backupRoot'])).resolve()
    if not root.exists():
        return []
    rows = []
    for path in root.iterdir():
        try:
            row = backup_row(profile, path)
        except FileNotFoundError:
            continue  # Another completed deployment may already have rotated this backup.
        if row:
            rows.append(row)
    return sorted(rows, key=lambda r: (r['modified'], r['name']), reverse=True)


@contextmanager
def static_lock(root, site):
    # Both the manual publisher and XWTool can target this same directory.
    with ExitStack() as stack:
        for lock in ('.cppet-web-test-publish.lock', '.cppet-static-release.lock', '.xwtool.lock'):
            stack.enter_context(locked(str(root), lock))
        for flag in root.glob('static-web.bak-manual-*/pending'):
            manifest = flag.parent / 'rollback.json'
            if (not flag.parent.is_symlink() and manifest.is_file()
                    and json.loads(manifest.read_bytes()).get('site') == str(site)):
                raise ValueError('站点有未完成的手动部署，请先处理该发布')
        yield


def static_snapshot(root, backup):
    if backup.resolve().is_relative_to(root):
        raise ValueError('备份文件必须位于站点目录之外')
    progress('backup')
    backup.parent.mkdir(parents=True, exist_ok=True)
    temp = backup.with_name('.xwtool-' + uuid.uuid4().hex)
    try:
        run(['tar', '-czf', str(temp), '-C', str(root), '.'], timeout=600)
        run(['tar', '-tzf', str(temp)], timeout=120)
        os.replace(temp, backup)
    finally:
        temp.unlink(missing_ok=True)


def live_path(root, name):
    path = root / relative(name)
    if path.resolve() != path or (path.exists() and not path.is_file()):
        raise ValueError('站点文件类型或路径已改变：' + name)
    for parent in path.parents:
        if parent == root:
            break
        if parent.exists() and not parent.is_dir():
            raise ValueError('站点目录发生冲突：' + name)
    return path


def unpack_snapshot(profile, archive, stage):
    hashes = {}
    with tarfile.open(archive, mode='r:gz') as tar:
        members = tar.getmembers()
        # Older CLI archives were made one level above static-web.
        names = {PurePosixPath(m.name) for m in members if m.isfile()}
        top = [p.parent for p in names if p.name == 'index.html' and len(p.parts) == 2
               and p.parent / 'flutter_bootstrap.js' in names]
        if PurePosixPath('index.html') in names:
            prefix = PurePosixPath('.')
        elif len(top) == 1:
            prefix = top[0]
        else:
            raise ValueError('备份缺少可识别的站点入口')
        for member in counted('unpack', members):
            path = PurePosixPath(member.name)
            if path.is_absolute() or '..' in path.parts:
                raise ValueError('备份含无效路径')
            if member.isdir() or not path.is_relative_to(prefix):
                continue
            name = relative(str(path.relative_to(prefix)))
            if protected_file(name, profile):
                continue
            if not member.isfile() or name in hashes:
                raise ValueError('备份含链接、重复文件或特殊文件：' + name)
            dest = stage / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            with tar.extractfile(member) as source, dest.open('xb') as out:
                shutil.copyfileobj(source, out)
            hashes[name] = digest(dest.read_bytes())
    if not {'index.html', 'flutter_bootstrap.js', 'version.json'} <= hashes.keys():
        raise ValueError('静态备份缺少首页、启动脚本或版本文件')
    return hashes


def restore_static(profile, source, backup, *, save_current=None, after_write=None, prepared_files=None):
    root = Path(absolute(profile['staticRoot'])).resolve(strict=True)
    if backup.resolve().is_relative_to(root):
        raise ValueError('备份目录必须位于站点目录之外')
    with tempfile.TemporaryDirectory(dir=backup.parent, prefix='.xw-restore-') as temp:
        work = Path(temp)
        manual = source.is_dir()
        if prepared_files is not None:
            stage, files = source, prepared_files
        elif manual:
            record = json.loads((source / 'rollback.json').read_bytes())
            files, after = record['before'], record['after']
            stage = source / 'web'
            if stage.is_symlink() or not files.keys() <= after.keys():
                raise ValueError('手动发布备份清单无效')
            for name, value in after.items():
                if protected_file(name, profile):
                    raise ValueError('备份尝试覆盖受保护的资源')
                p = live_path(root, name)
                if (digest(p.read_bytes()) if p.exists() else None) not in (files.get(name), value):
                    raise ValueError('手动备份之后已有其他部署修改文件：' + name)
        else:
            stage = work / 'web'
            files = unpack_snapshot(profile, source, stage)
        if 'index.html' not in files:
            raise ValueError('备份缺少首页')
        previous = work / 'previous'
        for name, sha in counted('validate', files.items()):
            live_path(root, name)
            if digest(live_path(stage.resolve(), name).read_bytes()) != sha:
                raise ValueError('备份文件校验失败：' + name)
        public_hashes = {name: files[name] for name in ('index.html', 'flutter_bootstrap.js', 'version.json')
                         if name in files}
        html = (stage / 'index.html').read_bytes()
        main = re.search(rb'\bmain\.([0-9a-f]{16})\.dart\.js\b', html)
        if main:
            name = main[0].decode()
            # The manual publisher preserves an old hashed dependency in place if it was never overwritten.
            path = live_path(stage.resolve() if name in files else root, name)
            if not path.is_file() or not (sha := digest(path.read_bytes())).startswith(main[1].decode()):
                raise ValueError('备份首页引用的 Flutter 主包缺失或校验失败')
            public_hashes[name] = sha
        # A newer precompressed sibling can make nginx serve different bytes after restore.
        stale = {name + ext for name in files for ext in ('.br', '.gz')
                 if not name.endswith(('.br', '.gz')) and name + ext not in files
                 and not protected_file(name + ext, profile) and live_path(root, name + ext).is_file()}
        ordered = sorted(files.keys() | stale, key=publish_order)
        # Save each affected old byte before the first write for failure recovery.
        for name in ordered:
            p = live_path(root, name)
            if p.is_file():
                old = previous / name
                old.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(p, old)
        if save_current is None:
            static_snapshot(root, backup)
        else:
            save_current()
        touched = []
        try:
            for name in counted('install', ordered):
                p = root / name
                if name in stale:
                    p.unlink()
                else:
                    atomic(p, (stage / name).read_bytes())
                touched.append(name)
            for name, sha in counted('verify', files.items()):
                if digest((root / name).read_bytes()) != sha:
                    raise ValueError('回滚后校验失败：' + name)
            if after_write is not None:
                after_write()
        except Exception:
            for name in sorted(touched, key=publish_order):
                old = previous / name
                if old.is_file():
                    atomic(root / name, old.read_bytes(), old.stat().st_mode & 0o777)
                else:
                    (root / name).unlink(missing_ok=True)
            raise
    return dict(backup=str(backup), restored=str(source), files=len(files),
                publicHashes=public_hashes)


def install_bridge(profile, backup, data, expected=None, verify=None):
    p = Path(absolute(profile['bridgeFile']))
    old = p.read_bytes()
    if expected is not None and digest(old) != expected:
        raise ValueError('Bridge changed since comparison; refresh its SHA-256')
    compile(data, str(p), 'exec')
    mode = p.stat().st_mode & 0o777
    progress('backup')
    atomic(backup, old, mode)
    progress('bridgeInstall')
    atomic(p, data, mode)
    try:
        progress('restart')
        restart(profile)
        if verify is not None:
            verify()
    except Exception:
        atomic(p, old, mode)
        restart(profile)
        raise
    return {'backup': str(backup), 'before': digest(old), 'after': digest(data)}


def restore_backup(request):
    profile = request['profile']
    root = Path(absolute(profile['backupRoot'])).resolve()
    name, kind = request['name'], request['kind']
    if kind not in ('static', 'bridge', 'full') or name != Path(name).name:
        raise ValueError('请选择当前服务器备份清单中的文件')
    source = root / name
    gate = static_lock(root, Path(absolute(profile['staticRoot'])).resolve()) if kind != 'bridge' else locked(str(root))
    with gate:
        require_current_paths(profile)
        row = backup_row(profile, source)
        if not row or row['kind'] != kind or row['revision'] != request['revision']:
            raise ValueError('备份已变化，请刷新备份列表并重新确认')
        stamp = time.strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:8]
        if kind == 'full':
            return restore_full(profile, source, root / ('full-' + stamp + '.zip'))
        if kind == 'static':
            return restore_static(profile, source, root / ('static-' + stamp + '.tgz'))
        result = install_bridge(profile, root / ('bridge-' + stamp + '.py'), source.read_bytes())
        return dict(result, restored=str(source))


BRIDGE_MEMBER = 'backend/script/web_dev_server.py'


def full_release(bundle, profile, target, stage=None):
    if target not in (('production',) if profile['environment'] == 'production' else ('development', 'pre')):
        raise ValueError('整站 ZIP 的目标环境与服务器配置不匹配')
    entries = bundle.infolist()
    names = {i.filename for i in entries}
    if (len(entries) != len(names) or len(names) > 20000
            or sum(i.file_size for i in entries) > 1024 ** 3
            or not {'release.json', 'checksums.sha256', BRIDGE_MEMBER} <= names):
        raise ValueError('请选择 CPPetClient 打包生成的完整整站发布 ZIP')
    for item in entries:
        name = item.filename
        if (relative(name) != name or '\\' in name or item.is_dir()
                or (item.external_attr >> 28) not in (0, 8)):
            raise ValueError('整站包包含无效路径或非常规文件')
    manifest = json.loads(bundle.read('release.json'))
    info = manifest.get('frontend', {})
    env = 'production' if target == 'production' else 'development'
    if (manifest.get('formatVersion') != 1 or manifest.get('scope') != 'full'
            or manifest.get('releaseTarget') != target or info.get('releaseTarget') != target
            or info.get('webEnv') != env or info.get('mode') != 'release' or info.get('baseHref', '/') != '/'):
        raise ValueError('整站 ZIP 的打包范围或环境不匹配')
    sums = {}
    for line in bundle.read('checksums.sha256').decode().splitlines():
        match = re.fullmatch(r'([a-f0-9]{64})  (.+)', line)
        if not match or match[2] in sums:
            raise ValueError('整站包的文件校验清单无效')
        sums[match[2]] = match[1]
    if sums.keys() != names - {'checksums.sha256'}:
        raise ValueError('整站包文件与校验清单不一致')
    files = {}
    for name, sha in counted('validate', sums.items()):
        dest = None
        if name.startswith('web/'):
            web_name = relative(name[4:])
            if protected_file(web_name, profile):
                raise ValueError('整站包包含受保护的静态资源：' + web_name)
            files[web_name] = sha
            if stage is not None:
                dest = stage / web_name
                dest.parent.mkdir(parents=True, exist_ok=True)
        h = hashlib.sha256()
        with bundle.open(name) as source, (dest.open('xb') if dest else nullcontext()) as out:
            for block in iter(lambda: source.read(1024 * 1024), b''):
                h.update(block)
                if out:
                    out.write(block)
        if h.hexdigest() != sha:
            raise ValueError('整站包文件校验失败：' + name)
    main_js = relative(info['startup']['mainJsPath'])
    if (not {'index.html', 'flutter_bootstrap.js', 'assets/AssetManifest.bin', 'version.json', main_js} <= files.keys()
            or files[main_js] != info.get('mainJsSHA256') or sums[BRIDGE_MEMBER] != manifest.get('backendSHA256')):
        raise ValueError('整站包缺少 Web 资源或组件摘要不一致')
    version = json.loads(bundle.read('web/version.json'))
    if (version.get('version') != info['webAppVersion']
            or int(version['build_number']) != int(info['webBuildNumber'])):
        raise ValueError('整站包的 Web 版本信息不一致')
    bridge = bundle.read(BRIDGE_MEMBER)
    compile(bridge, BRIDGE_MEMBER, 'exec')
    return info, files, bridge


def production_site():
    """从 nginx -T 中读取正式站已加载的独立 vhost。遇到多 root 交由操作人指定。"""
    config = run(['nginx', '-T']).decode()
    sections = re.split(r'^# configuration file (.+):\s*$', config, flags=re.MULTILINE)
    roots = set()
    for filename, body in zip(sections[1::2], sections[2::2]):
        if Path(filename).name != 'pet365.net.conf':
            continue
        # server 下的 root 和首页 location 的 root 才能作为站点目录。
        # ACME 等独立 location 也可能拥有自己的 root。
        tokens = re.findall(r'''#[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[{};]|(?:\$\{\w+\}|[^\s{};#"'])+''', body)
        blocks, words = [], []
        for token in tokens:
            if token.startswith('#'):
                continue
            if token == '{':
                blocks.append(tuple(words))
                if blocks == [('server',)]:
                    hostnames, server_root, home_roots = set(), set(), set()
            elif token == '}':
                if blocks == [('server',)] and 'pet365.net' in hostnames:
                    roots.update(home_roots or server_root)
                if blocks:
                    blocks.pop()
            elif token == ';':
                if blocks == [('server',)] and words[:1] == ['server_name']:
                    hostnames.update(words[1:])
                if words[:1] == ['root'] and len(words) == 2:
                    if blocks == [('server',)]:
                        server_root.add(words[1])
                    elif len(blocks) == 2 and blocks[0] == ('server',) and blocks[1] in (
                            ('location', '/'), ('location', '=', '/'), ('location', '^~', '/')):
                        home_roots.add(words[1])
            else:
                words.append(token.strip('"\''))
                continue
            words.clear()
    if len(roots) == 1:
        root = roots.pop()
        if Path(root).is_absolute() and '$' not in root:
            return Path(root)
    raise ValueError('无法从 Nginx 正式站配置唯一确定静态目录，请用 --site-dir 指定当前站点根目录')


def check_forward(version, build, live):
    def parts(value):
        return tuple(int(part) for part in value.split('.'))
    if parts(version) <= parts(live['version']) or int(build) <= int(live['build_number']):
        raise ValueError('正式包的版本与构建号必须高于源站')


def production_paths():
    site = production_site().resolve(strict=True)
    program = Path('/srv/cppet/current/backend/script/web_dev_server.py').resolve(strict=True)
    if not site.is_dir() or not program.is_file():
        raise ValueError('正式 Web 根目录或 Bridge 程序无效')
    return dict(staticRoot=str(site), bridgeFile=str(program))


def require_current_paths(profile):
    if profile.get('preset') == 'cppetProduction':
        for key, path in production_paths().items():
            if profile.get(key) != path:
                raise ValueError('正式站实际部署目录已切换，请重新预览')


def production_plans(profile):
    pid = run(['systemctl', 'show', '-p', 'MainPID', '--value', 'cppet-bridge.service']).decode().strip()
    if not pid.isdecimal() or int(pid) <= 0:
        raise ValueError('正式 Bridge 未运行')
    proc = Path('/proc') / pid
    args = (proc / 'cmdline').read_bytes().split(b'\0')
    if not any(arg.startswith(b'/') and arg.endswith(b'/web_dev_server.py')
               and Path(os.fsdecode(arg)).resolve() == Path(profile['bridgeFile']) for arg in args):
        raise ValueError('正式服务进程入口与待更新路径不一致')
    prefix = b'WEB_SUBSCRIPTION_PLANS_URL='
    urls = [v[len(prefix):].decode() for v in (proc / 'environ').read_bytes().split(b'\0') if v.startswith(prefix)]
    if len(urls) != 1:
        raise ValueError('正式 Bridge 缺少唯一生效的 WEB_SUBSCRIPTION_PLANS_URL')
    url = https(urls[0])
    source = fetch(url, limit=2 * 1024 * 1024)
    if not isinstance(json.loads(source), dict) or digest(source) != digest(fetch(profile['healthUrl'], limit=2 * 1024 * 1024)):
        raise ValueError('正式套餐接口与生效源文件不一致')
    # Keep the potentially signed URL out of UI receipts.
    return dict(source=digest(url.encode()), sha256=digest(source))


def verify_production_bridge(profile, plans):
    if not check_health(profile['healthUrl'], plans['sha256']) or production_plans(profile) != plans:
        raise ValueError('正式 Bridge 套餐来源或响应发生变化')


def bridge_review(profile, candidate):
    import ast
    def symbols(data):
        tree = ast.parse(data)
        routes = {n.value for n in ast.walk(tree) if isinstance(n, ast.Constant)
                  and isinstance(n.value, str) and re.fullmatch(r'/(?:api|__cppet)/[A-Za-z0-9_./-]+', n.value)}
        return routes
    current = Path(profile['bridgeFile']).read_bytes()
    existing, new = symbols(current), symbols(candidate)
    lines = ['Bridge SHA-256：' + digest(current) + ' → ' + digest(candidate)]
    for label, diff in [('新增路由路径', new - existing), ('移除路由路径', existing - new)]:
        if diff:
            lines.append(label + '：' + '、'.join(sorted(diff)))
    return '\n'.join(lines)


def bridge_candidate(path, target, expected=None):
    path = Path(path)
    raw = path.read_bytes()
    if expected and digest(raw) != expected:
        raise ValueError('Bridge 候选包和构建摘要不一致')
    if path.suffix.lower() != '.zip':
        data = raw
    else:
        with zipfile.ZipFile(io.BytesIO(raw)) as bundle:
            names = bundle.namelist()
            if len(names) != len(set(names)) or not {'release.json', BRIDGE_MEMBER, 'checksums.sha256'} <= set(names):
                raise ValueError('请选择完整的 Bridge 发布 ZIP')
            manifest = json.loads(bundle.read('release.json'))
            if (manifest.get('formatVersion'), manifest.get('scope'), manifest.get('releaseTarget')) != (1, 'bridge', target):
                raise ValueError('Bridge ZIP 的环境或范围与目标不匹配')
            data = bundle.read(BRIDGE_MEMBER)
            sha = digest(data)
            if sha != manifest.get('backendSHA256') or f'{sha}  {BRIDGE_MEMBER}' not in bundle.read('checksums.sha256').decode().splitlines():
                raise ValueError('Bridge ZIP 文件摘要不一致')
    compile(data, str(path), 'exec')
    return data


def full_baseline(profile, files, archive_sha):
    root = Path(absolute(profile['staticRoot'])).resolve(strict=True)
    bridge = Path(absolute(profile['bridgeFile']))
    if bridge.is_symlink() or not bridge.is_file():
        raise ValueError('请核对当前服务器的 Bridge 程序路径')
    names = set(files)
    for name in files:
        if not name.endswith(('.gz', '.br')):
            names.update(name + ext for ext in ('.gz', '.br') if not protected_file(name + ext, profile))
    live = {}
    for name in sorted(names):
        path = live_path(root, name)
        live[name] = file_hash(path) if path.is_file() else None
    old_bridge = file_hash(bridge)
    fingerprint = digest(json.dumps([archive_sha, full_target(profile), live, old_bridge], sort_keys=True).encode())
    extra = {}
    if profile.get('preset') == 'cppetProduction':
        plans = production_plans(profile)
        extra = dict(plans=plans, sourceVersion=json.loads((root / 'version.json').read_bytes()))
        fingerprint = digest(json.dumps([fingerprint, plans], sort_keys=True).encode())
    return dict(candidate=fingerprint, **extra, files=len(files), changed=[n for n in files if files[n] != live[n]],
                previousBridgeSHA256=old_bridge)


def publish_full(request):
    profile, target = request['profile'], request['target']
    https(profile['healthUrl'])
    packed = base64.b64decode(request['data'], validate=True)
    if digest(packed) != request['sha256']:
        raise ValueError('整站 ZIP 上传校验失败')
    backup_root = Path(absolute(profile['backupRoot'])).resolve()
    site = Path(absolute(profile['staticRoot'])).resolve(strict=True)
    if backup_root.is_relative_to(site):
        raise ValueError('整站备份目录必须位于站点之外')
    backup_root.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=backup_root, prefix='.xw-full-publish-') as tmp:
        work = Path(tmp)
        with zipfile.ZipFile(io.BytesIO(packed)) as bundle:
            info, files, bridge = full_release(bundle, profile, target, work / 'web')
        with static_lock(backup_root, site):
            require_current_paths(profile)
            baseline = full_baseline(profile, files, request['sha256'])
            if baseline['candidate'] != request['expected']:
                raise ValueError('整站 ZIP 或源站文件已变化，请重新预览')
            if target == 'production':
                live = json.loads((site / 'version.json').read_bytes())
                check_forward(info['webAppVersion'], info['webBuildNumber'], live)
            stamp = time.strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:8]
            backup = backup_root / ('full-' + stamp + '.zip')
            def verify_bridge():
                progress('health')
                if baseline.get('plans'):
                    verify_production_bridge(profile, baseline['plans'])
                if (file_hash(Path(profile['bridgeFile'])) != digest(bridge)
                        or not check_health(profile['healthUrl'])):
                    raise ValueError('Bridge 程序或健康检查未通过')
            try:
                result = restore_static(profile, work / 'web', backup,
                    prepared_files=files, save_current=lambda: full_snapshot(profile, backup),
                    after_write=lambda: install_bridge(profile, work / 'previous.py', bridge,
                                                       baseline['previousBridgeSHA256'], verify_bridge))
            except Exception as error:
                if backup.is_file():
                    raise ValueError('整站发布失败，请核对源站状态。整站恢复点：' + str(backup)
                                     + '。' + str(error)) from error
                raise
            result.pop('restored')
            result.pop('publicHashes')
            return dict(result, health='HTTP success', bridgeSHA256=digest(bridge))


def full_package_path(request, target):
    selected = request.get('localPath', '').strip()
    if selected:
        path = Path(selected).expanduser().resolve()
    else:
        setting = request.get('artifactsDir')
        if not setting:
            raise ValueError('请选择整站 ZIP，或在环境设置中指定项目或产物目录')
        root = Path(setting).expanduser().resolve(strict=True)
        pattern = re.compile(r'cppet-web-server-' + re.escape(target) + r'-(\d{8}-\d{6})\.zip')
        options = [(p.name, p) for p in root.rglob('cppet-web-server-' + target + '-*.zip')
                   if pattern.fullmatch(p.name) and p.is_file() and not p.is_symlink()]
        if not options:
            raise ValueError('产物目录内没有当前环境的整站 ZIP')
        newest = max(name for name, _ in options)
        matches = [p for name, p in options if name == newest]
        if len(matches) != 1:
            raise ValueError('发现多个同时间的整站 ZIP，请手动指定')
        path = matches[0]
    if not path.is_file() or path.suffix.lower() != '.zip':
        raise ValueError('请选择本地整站发布 ZIP')
    return path


def full_action(request, remote):
    profile, target = request['profile'], request['releaseTarget']
    progress('prepare')
    path = full_package_path(request, target)
    with path.open('rb') as source:
        data = source.read()
    sha = digest(data)
    if request.get('packageSHA256') and sha != request['packageSHA256']:
        raise ValueError('整站 ZIP 与已选择的构建摘要不符')
    with zipfile.ZipFile(io.BytesIO(data)) as bundle:
        info, files, bridge = full_release(bundle, profile, target)
    if request['action'] == 'previewFull':
        progress('baseline')
        result = remote.call('fullBaseline', profile=profile, files=files, sha256=sha,
                             **({'candidateBridge': base64.b64encode(bridge).decode()} if profile.get('preset') == 'cppetProduction' else {}))
        if profile.get('preset') == 'cppetProduction':
            check_forward(info['webAppVersion'], info['webBuildNumber'], result['sourceVersion'])
        return dict(result, archive=str(path), sha256=sha, buildInfo=info,
                    bridgeChanged=result['previousBridgeSHA256'] != digest(bridge))
    progress('send')
    result = remote.call('publishFull', profile=profile, target=target, sha256=sha,
                         expected=request['expected'], data=base64.b64encode(data).decode())
    if request.get('verifyPublicResources', True):
        verify_public_files(result, profile['baseUrl'], {n: files[n] for n in
                            ('index.html', 'flutter_bootstrap.js', info['startup']['mainJsPath'], 'version.json')})
    else:
        result['publicVerification'] = 'skipped'
    return dict(result, archive=str(path), sha256=sha)


def plan_runtime(profile):
    test = profile['environment'] == 'test'
    pid = (Path('/tmp/cppet-bridge.pid').read_text() if test else
           run(['systemctl', 'show', '-p', 'MainPID', '--value', 'cppet-bridge.service']).decode()).strip()
    if not pid.isdecimal() or int(pid) <= 0:
        raise ValueError('无法确认当前 Bridge 进程')
    proc = Path('/proc') / pid
    args = (proc / 'cmdline').read_bytes().split(b'\0')
    script = Path('/data/cppet/web_dev_server.py' if test else '/srv/cppet/current/backend/script/web_dev_server.py')
    if not any((proc / 'cwd' / os.fsdecode(arg)).resolve() == script.resolve()
               for arg in args if arg.endswith(b'web_dev_server.py')):
        raise ValueError('当前进程与目标 Bridge 的程序不一致')
    env = dict(item.split(b'=', 1) for item in (proc / 'environ').read_bytes().split(b'\0') if b'=' in item)
    url = https(os.fsdecode(env.get(b'WEB_SUBSCRIPTION_PLANS_URL', b'')))
    restart_env = None
    if test:
        if proc.stat().st_uid != os.geteuid():
            raise ValueError('请使用运行中测试 Bridge 的系统身份重启')
        restart_env = dict(os.environ)
        restart_env['PYTHONPATH'] = os.fsdecode(env.get(b'PYTHONPATH', b''))
    return url, restart_env


def write_public_json(path, data):
    # Nginx may serve precompressed sidecars. Drop stale derived files before switching the identity body.
    for extension in ('.br', '.gz'):
        Path(str(path) + extension).unlink(missing_ok=True)
    mode = path.stat().st_mode & 0o777 if path.exists() else 0o644
    atomic(path, data, mode)


def worker(request):
    op = request['operation']
    if op == 'planHostingRoot':
        return {'root': str(production_site().resolve(strict=True))}
    if op == 'planLease':
        env = request['environment']
        if env not in ('test', 'production'):
            raise ValueError('未知套餐环境')
        marker = SUBSCRIPTION_BACKUPS / ('.xwtool-plans-' + env + '.active')
        with locked(SUBSCRIPTION_BACKUPS, '.xwtool-plans.lock'):
            if request['acquire']:
                if marker.exists() and time.time() - marker.stat().st_mtime < 3600:
                    raise ValueError('该环境有正在进行的套餐更新，请稍后重试')
                atomic(marker, request['token'].encode(), 0o600)
            elif marker.exists() and marker.read_text() == request['token']:
                marker.unlink()
        return {}
    if op in ('registerPlanSnapshot', 'replacePlanFile'):
        root = production_site().resolve(strict=True)
        if str(root) != request['root']:
            raise ValueError('正式站托管目录已切换，请重新执行')
        env = request['environment']
        if env not in ('test', 'production'):
            raise ValueError('未知套餐环境')
        with locked(SUBSCRIPTION_BACKUPS, '.xwtool-plans.lock'):
            if op == 'registerPlanSnapshot':
                catalog = safe_file(root, 'subscription-configs/catalog.json')
                value = json.loads(catalog.read_bytes()) if catalog.exists() else {'schema_version': 1, 'entries': []}
                version = request['snapshot'][:-5]
                if not isinstance(value.get('entries'), list):
                    raise ValueError('历史订阅版本清单格式无效')
                for entry in value['entries']:
                    if entry['environment'] == env and entry['version'] == version:
                        if entry['sha256'] != request['sha256'] or entry['url'] != request['url']:
                            raise ValueError('已有同名版本，内容或地址不同')
                        return {}
                now = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
                ids = sorted({key for group in request['plans'].values() for key in group})
                value['entries'].append(dict(environment=env, version=version, url=request['url'],
                                             sha256=request['sha256'], plan_ids=ids, published_at=now))
                value['updated_at'] = now
                write_public_json(catalog, (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode())
            else:
                fixed = safe_file(root, fixed_plan_name(env))
                data = base64.b64decode(request['data'], validate=True)
                if file_hash(fixed) != request['expected'] or digest(data) != request['sha256']:
                    raise ValueError('固定套餐文件已变化，请重新读取')
                write_public_json(fixed, data)
        return {}
    if op == 'productionPaths':
        return production_paths()
    if op == 'productionBridgePreview':
        profile = request['profile']
        candidate = base64.b64decode(request['data'], validate=True)
        require_current_paths(profile)
        return dict(sha256=file_hash(Path(profile['bridgeFile'])), candidateBridgeSHA256=digest(candidate),
                    plans=production_plans(profile), bridgeReview=bridge_review(profile, candidate))
    if op == 'fullBaseline':
        profile = request['profile']
        require_current_paths(profile)
        result = full_baseline(profile, request['files'], request['sha256'])
        if 'candidateBridge' in request:
            result['bridgeReview'] = bridge_review(profile, base64.b64decode(request['candidateBridge'], validate=True))
        return result
    if op == 'publishFull':
        return publish_full(request)
    if op == 'fullSnapshot':
        profile = request['profile']
        root = Path(absolute(profile['backupRoot'])).resolve()
        with static_lock(root, Path(absolute(profile['staticRoot'])).resolve(strict=True)):
            require_current_paths(profile)
            stamp = time.strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:8]
            backup = root / ('full-' + stamp + '.zip')
            full_snapshot(profile, backup)
            return {'backup': str(backup)}
    if op == 'backups':
        return {'backups': inventory(request['profile'])}
    if op == 'restore':
        return restore_backup(request)
    if op == 'probe':
        return {'python': sys.version.split()[0], 'user': run(['id', '-un']).decode().strip()}
    if op == 'inspect':
        p = Path(absolute(request['path'])).resolve()
        roots = [Path(absolute(r)).resolve() for r in request['roots']]
        if not any(p == r or p.is_relative_to(r) for r in roots):
            raise ValueError('Path is outside configured readRoots')
        if p.is_dir():
            return {'entries': [{'name': x.name, 'directory': x.is_dir(),
                                 'symlink': x.is_symlink()} for x in sorted(p.iterdir())][:500]}
        if p.stat().st_size > 1024 * 1024:
            raise ValueError('Only text files up to 1 MiB can be previewed')
        data = p.read_bytes()
        return {'text': data.decode('utf-8'), 'sha256': digest(data), 'bytes': len(data)}
    if op == 'hash':
        p = Path(absolute(request['path']))
        return {'sha256': digest(p.read_bytes()) if p.is_file() else None}
    if op == 'backupFile':
        p = Path(absolute(request['path']))
        data = p.read_bytes()
        if digest(data) != request['expected']:
            raise ValueError('File changed before backup')
        atomic(absolute(request['backup']), data, p.stat().st_mode & 0o777)
        return {'sha256': digest(data)}
    if op == 'replaceFile':
        p = Path(absolute(request['path']))
        data = base64.b64decode(request['data'], validate=True)
        if digest(p.read_bytes()) != request['expected'] or digest(data) != request['sha256']:
            raise ValueError('File changed before atomic replacement')
        atomic(p, data, p.stat().st_mode & 0o777)
        return {'sha256': digest(data)}
    if op == 'stage':
        root = Path(absolute(request['path']))
        root.mkdir(parents=True, exist_ok=False)
        with tarfile.open(fileobj=io.BytesIO(base64.b64decode(request['data'], validate=True)), mode='r:gz') as tar:
            for member in counted('unpack', tar.getmembers()):
                if not member.isfile():
                    raise ValueError('Archive contains nonregular files')
                p = safe_file(str(root), member.name)
                atomic(p, tar.extractfile(member).read())
        return {'staged': True}
    if op == 'uploadPlan':
        site = production_site().resolve(strict=True)
        if str(site) != request['root'] or request['environment'] not in ('test', 'production'):
            raise ValueError('套餐托管目标已变化')
        path = safe_file(site, 'subscription-configs/' + request['environment'] + '/' + request['snapshot'])
        return worker(dict(request, operation='upload', path=str(path), immutable=True))
    if op == 'upload':
        data = base64.b64decode(request['data'], validate=True)
        p = Path(absolute(request['path']))
        if digest(data) != request['sha256']:
            raise ValueError('Transport checksum mismatch')
        if request.get('immutable'):
            p.parent.mkdir(parents=True, exist_ok=True)
            temporary = p.parent / ('.xwtool-' + uuid.uuid4().hex)
            try:
                atomic(temporary, data)
                try:
                    os.link(temporary, p)
                except FileExistsError:
                    if digest(p.read_bytes()) != digest(data):
                        raise ValueError('Immutable snapshot already exists with different content')
            finally:
                temporary.unlink(missing_ok=True)
        else:
            atomic(p, data, request.get('mode', 0o644))
        return {'sha256': digest(p.read_bytes())}
    if op == 'static':
        root = Path(absolute(request['root'])).resolve()
        backup = Path(absolute(request['backup']))
        files = request['files']
        for name in files:
            safe_file(str(root), name)
        if request.get('dryRun'):
            changed = [n for n, h in files.items() if not (root / n).is_file() or
                       digest((root / n).read_bytes()) != h]
            return {'changed': changed, 'files': len(files), 'deletions': 0}
        stage = Path(absolute(request['stage']))
        with static_lock(backup.parent, root):
            if request.get('productionSite'):
                if str(production_site().resolve(strict=True)) != str(root):
                    raise ValueError('正式站根目录已切换，请重新预览')
                live = json.loads((root / 'version.json').read_bytes())
                check_forward(request['version']['version'], request['version']['build_number'], live)
            if root.exists():
                static_snapshot(root, backup)
            for name, value in counted('validate', files.items()):
                if digest(safe_file(str(stage), name).read_bytes()) != value:
                    raise ValueError('Staged file checksum mismatch: ' + name)
            # Copy dependencies before entrypoints. Never delete unrelated server content.
            for name in counted('install', sorted(files, key=publish_order)):
                atomic(safe_file(str(root), name), safe_file(str(stage), name).read_bytes())
            for name, value in counted('verify', files.items()):
                if digest(safe_file(str(root), name).read_bytes()) != value:
                    raise ValueError('Published checksum mismatch: ' + name)
        return {'backup': str(backup), 'files': len(files), 'deletions': 0}
    if op == 'bridge':
        profile = request['profile']
        backup = Path(absolute(request['backup']))
        with locked(str(backup.parent)):
            require_current_paths(profile)
            plans = None
            if profile.get('preset') == 'cppetProduction':
                plans = production_plans(profile)
                if plans != request.get('plans'):
                    raise ValueError('正式套餐基线已变化，请重新预览')
            return install_bridge(profile, backup, base64.b64decode(request['data'], validate=True),
                                  request['expected'] or '',
                                  (lambda: verify_production_bridge(profile, plans)) if plans else None)
    if op == 'restart':
        restart(request['profile'])
        return {'restarted': True}
    if op in ('subscription', 'restorePlanOverride'):
        profile = request['profile']
        dropin = Path(absolute(profile['bridgeDropin']))
        backup = Path(absolute(request['backup']))
        url = https(request['url']) if op == 'subscription' else ''
        if any(c in url for c in ['"', '\n', '\r', '%', '\\']):
            raise ValueError('URL cannot be represented in systemd Environment safely')
        with locked(str(backup.parent)):
            old = dropin.read_bytes()
            if digest(old) != request['expected']:
                raise ValueError('Drop-in changed since comparison; refresh SHA-256')
            shell_export = profile.get('subscriptionOverrideType') == 'shellExport'
            managed = profile.get('managedSubscription') is True
            restart_env = None
            if managed:
                live_url, restart_env = plan_runtime(profile)
            if op == 'restorePlanOverride':
                data = backup.read_bytes()
            elif managed:
                # Replace exactly the live URL, preserving quotes, inline shell assignments and all other bytes.
                pattern = rb'''(?<![A-Za-z0-9_])WEB_SUBSCRIPTION_PLANS_URL=["']?(''' + re.escape(live_url.encode()) + rb''')(?=["'\s]|$)'''
                matches = list(re.finditer(pattern, old))
                if len(matches) != 1 or old.count(live_url.encode()) != 1:
                    raise ValueError('运行中 Bridge 的套餐 URL 与覆盖层不一致，请核对服务配置')
                first, last = matches[0].span(1)
                data = old[:first] + url.encode() + old[last:]
                atomic(backup, old, 0o600)
            else:
                text = old.decode()
                pattern = (r'(?m)^[ \t]*export WEB_SUBSCRIPTION_PLANS_URL=[^\r\n]*$' if shell_export else
                           r'''(?m)^[ \t]*Environment=(?:"WEB_SUBSCRIPTION_PLANS_URL=[^"\r\n]*"|'WEB_SUBSCRIPTION_PLANS_URL=[^'\r\n]*'|WEB_SUBSCRIPTION_PLANS_URL=(?:"[^"\r\n]*"|'[^'\r\n]*'|[^\s"'\r\n]+))[ \t]*$''')
                if len(re.findall(pattern, text)) != 1:
                    raise ValueError('Require exactly one dedicated WEB_SUBSCRIPTION_PLANS_URL override line')
                line = ('export WEB_SUBSCRIPTION_PLANS_URL=' + shlex.quote(url) if shell_export else
                        'Environment="WEB_SUBSCRIPTION_PLANS_URL=' + url + '"')
                data = re.sub(pattern, lambda _: line, text).encode()
                atomic(backup, old, dropin.stat().st_mode & 0o777)
            original = dropin.stat()
            def install(content):
                atomic(dropin, content, original.st_mode & 0o777)
                if os.geteuid() == 0:
                    os.chown(dropin, original.st_uid, original.st_gid)
            install(data)
            try:
                if not shell_export:
                    run(profile.get('daemonReloadArgv') or ['systemctl', 'daemon-reload'])
                restart(profile, env=restart_env)
                if managed and op == 'subscription' and plan_runtime(profile)[0] != url:
                    raise ValueError('Bridge 进程仍在使用其他套餐 URL')
                if managed and op == 'restorePlanOverride' and digest(plan_runtime(profile)[0].encode()) != request['previousSource']:
                    raise ValueError('原 Bridge 套餐指向未恢复')
            except Exception:
                install(old)
                if not shell_export:
                    run(profile.get('daemonReloadArgv') or ['systemctl', 'daemon-reload'])
                restart(profile, env=restart_env)
                raise
        result = {'backup': str(backup), 'before': digest(old), 'after': digest(data)}
        if managed:
            result['previousSource'] = digest(live_url.encode())
        return result
    raise ValueError('Unknown worker operation')


def web_files(directory, protected):
    root = Path(directory).resolve()
    if (root / 'web/index.html').is_file():
        root /= 'web'
    required = ['index.html', 'flutter_bootstrap.js', 'version.json',
                'assets/AssetManifest.bin']
    if any(not (root / n).is_file() for n in required):
        raise ValueError('Select the complete CPPetClient release web directory')
    if not list(root.glob('main*.js')):
        raise ValueError('Missing main JS')
    files = {}
    for p in root.rglob('*'):
        if p.is_symlink():
            raise ValueError('Symlinks are not allowed in frontend releases')
        if not p.is_file():
            continue
        name = p.relative_to(root).as_posix()
        if any(name == x or name.startswith(x.rstrip('/') + '/') for x in protected):
            raise ValueError('Release attempts to overwrite protected resource: ' + name)
        if re.search(r'(?i)(^|/)(\.env[^/]*|.*\.(pem|key|p12|mobileprovision))$', name):
            raise ValueError('Private resource detected in frontend release')
        files[name] = digest(p.read_bytes())
    return root, files


def validate_plans(data):
    value = json.loads(data)
    if not isinstance(value, dict) or not value:
        raise ValueError('Expected language-grouped subscription JSON')
    summary = {}
    for language, group in value.items():
        if not isinstance(group, dict) or not isinstance(group.get('plans'), list):
            raise ValueError('Each language must contain a plans array')
        ids = []
        for plan in group['plans']:
            if not isinstance(plan, dict) or not isinstance(plan.get('id'), str) or not plan['id']:
                raise ValueError('Every plan requires a nonempty id')
            if plan['id'] in ids:
                raise ValueError('Duplicate plan id')
            ids.append(plan['id'])
            for key in ['price', 'original_price', 'breeze_price']:
                if key in plan and (type(plan[key]) not in (int, float) or
                                    not 0 <= plan[key] < float('inf')):
                    raise ValueError('Invalid plan amount: ' + key)
            for key in ('periodCount', 'totalPeriods'):
                if key in plan and (type(plan[key]) is not int or plan[key] <= 0):
                    raise ValueError('Invalid subscription period: ' + key)
        summary[language] = ids
    return summary


def verify_public_files(result, url, hashes, version=None):
    progress('public')
    try:
        if version is not None:
            result['publicVersionMatches'] = json.loads(fetch(url.rstrip('/') + '/version.json')) == version
        result['publicAssets'] = {name: digest(fetch(url.rstrip('/') + '/' + name)) == sha
                                  for name, sha in counted('public', hashes.items())}
        passed = all(result['publicAssets'].values()) and result.get('publicVersionMatches', True)
        result['publicVerification'] = 'passed' if passed else 'mismatch'
    except Exception:
        result['publicVerification'] = 'incomplete'
    if result['publicVerification'] != 'passed':
        result.update(status='needs-attention', reason='源站写入已完成，公网静态资源未通过校验')


def main(request):
    action = request['action']
    if request.get('includeBackupInventory') is False or action not in ('publishStatic', 'updateBridge', 'restartBridge', 'restoreBackup', 'createFullBackup'):
        return perform(request)
    result = perform(request)
    progress('inventory')
    profile = request['profile']
    passwords = request.get('sessionPasswords', {})
    try:
        remote = Remote(profile['ssh'], passwords.get('ssh'), passwords.get('sshSudo'))
        if profile.get('preset') == 'cppetProduction':
            profile = dict(profile, **remote.call('productionPaths'))
        result.update(remote.call('backups', profile=profile))
    except Exception:
        result['backupsError'] = '服务器备份列表读取失败，可单独刷新'
    return result


SUBSCRIPTION_ACTIONS = ('uploadSubscription', 'activateSubscription', 'publishSubscription', 'dropinHash')
PRODUCTION_HOST = '129.226.55.28'
TEST_HOST = '43.173.75.135'
SUBSCRIPTION_BACKUPS = Path('/srv/cppet/backups')


def fixed_plan_name(environment):
    return 'pet365_subscribe_prod.json' if environment == 'production' else 'pet365_subscribe.json'


def cppet_plans_profile(profile):
    prod = profile['environment'] == 'production'
    host = profile['ssh'].get('host')
    base = profile.get('baseUrl', '').rstrip('/')
    prod_urls = ('https://pet365.net', 'https://www.pet365.net')
    test_url = 'https://testxps2jq.pet365.net'
    if (profile.get('preset') not in ('cppetTest', 'cppetProduction')
            and host not in (PRODUCTION_HOST, TEST_HOST) and base not in (*prod_urls, test_url)):
        return None
    if host != (PRODUCTION_HOST if prod else TEST_HOST) or base not in (prod_urls if prod else (test_url,)):
        raise ValueError('套餐启用环境与 Bridge 的主机或站点不匹配')
    if not prod and (profile.get('hostingSsh') or {}).get('host') != PRODUCTION_HOST:
        raise ValueError('测试套餐也需要正式服托管连接')
    fixed = fixed_plan_name(profile['environment'])
    folder = 'subscription-configs/' + profile['environment']
    base_fixed = 'https://pet365.net/' + fixed
    queries = ['20261111'] if prod else ['20261111-1811', '20261112-1422']
    return dict(profile, managedSubscription=True, subscriptionDirectory=folder, subscriptionBaseUrl='https://pet365.net/' + folder,
                fixedFile=fixed, fixedUrls=[base_fixed] + [base_fixed + '?v=' + v for v in queries],
                backupRoot=str(SUBSCRIPTION_BACKUPS) if prod else '/data/cppet',
                bridgeDropin='/etc/systemd/system/cppet-bridge.service.d/90-subscription-plans.conf' if prod else '/data/cppet/restart.sh',
                subscriptionOverrideType='systemd' if prod else 'shellExport',
                bridgeService='cppet-bridge.service' if prod else '',
                bridgeRestartArgv=['systemctl','restart','cppet-bridge.service'] if prod else ['/bin/bash','/data/cppet/restart.sh'],
                daemonReloadArgv=['systemctl','daemon-reload'])


def subscription_action(request, profile, remote, host, managed, stamp):
    action = request['action']
    data = Path(request['localPath']).read_bytes()
    plans = validate_plans(data)
    folder = relative(profile['subscriptionDirectory'])
    expected_folder = 'production' if profile['environment'] == 'production' else 'test'
    if PurePosixPath(folder).name != expected_folder:
        raise ValueError('Snapshot folder must end with target environment')
    sha = digest(data)
    if action == 'activateSubscription' and not request.get('snapshot'):
        raise ValueError('请选择已上传的套餐候选')
    snapshot = request.get('snapshot') or (time.strftime('%Y%m%d-%H%M%S') + '-' + sha[:8] + '.json')
    if not re.fullmatch(r'[a-zA-Z0-9_-]+\.json', snapshot):
        raise ValueError('Invalid snapshot name')
    location = str(safe_file(profile['hostingRoot'], folder + '/' + snapshot))
    url = https(profile['subscriptionBaseUrl'].rstrip('/') + '/' + snapshot)
    if action in ('uploadSubscription', 'publishSubscription'):
        progress('send')
        upload = dict(data=base64.b64encode(data).decode(), sha256=sha)
        if managed:
            host.call('uploadPlan', root=profile['hostingRoot'], environment=profile['environment'], snapshot=snapshot, **upload)
        else:
            host.call('upload', path=location, immutable=True, **upload)
        progress('public')
        if digest(fetch(url)) != sha:
            raise ValueError('Snapshot public URL hash mismatch; not activated')
        if managed:
            host.call('registerPlanSnapshot', root=profile['hostingRoot'], environment=profile['environment'],
                      snapshot=snapshot, sha256=sha, plans=plans, url=url)
        if action == 'uploadSubscription':
            return {'snapshot': snapshot, 'url': url, 'sha256': sha, 'plans': plans, 'activated': False}
    if (action == 'activateSubscription' and digest(fetch(url)) != sha) or host.call('hash', path=location)['sha256'] != sha:
        raise ValueError('Selected published snapshot differs from local JSON')
    fixed = str(safe_file(profile['hostingRoot'], profile['fixedFile']))
    fixed_name = fixed_plan_name(profile['environment'])
    if PurePosixPath(fixed).name != fixed_name:
        raise ValueError('Fixed entry filename does not match target environment')
    if not profile.get('fixedUrls'):
        raise ValueError('Configure fixedUrls including the original public URLs to check CDN caches')
    # Preserve fixed-file bytes before touching the bridge; no unrelated file writes.
    expected = request.get('expected')
    if managed and not expected:
        expected = remote.call('hash', path=profile['bridgeDropin'])['sha256']
    if not expected:
        raise ValueError('无法读取所选环境的 Bridge 套餐配置')
    fixed_before = host.call('hash', path=fixed)['sha256']
    if not fixed_before:
        raise ValueError('无法读取正式托管目录中的固定套餐文件')
    fixed_backup = profile['hostingRoot'] + '/.xwtool-subscription-backups/' + stamp + '.json'
    if managed:
        fixed_backup = str(SUBSCRIPTION_BACKUPS / ('subscription-' + profile['environment'] + '-' + stamp + '.json'))
    # Backup is performed server-side so sensitive/old content never enters logs.
    host.call('backupFile', path=fixed, backup=fixed_backup, expected=fixed_before)
    progress('restart')
    override_backup = profile['backupRoot'] + '/subscription-' + stamp + '.conf'
    try:
        result = remote.call('subscription', profile=profile, expected=expected, url=url, backup=override_backup)
    except Exception as error:
        raise ValueError(f'Bridge 更新未确认，请核对套餐接口及覆盖层备份 {override_backup}。{error}') from error
    bridge_url = profile['baseUrl'].rstrip('/') + '/__cppet/config/subscription-plans'
    progress('health')
    if not check_health(bridge_url, sha):
        if managed:
            remote.call('restorePlanOverride', profile=profile, expected=result['after'], backup=result['backup'],
                            previousSource=result['previousSource'])
            return dict(result, status='needs-attention', reason='套餐接口校验失败，已恢复原 Bridge 配置并重启',
                        fixedBackup=fixed_backup, url=url, sha256=sha)
        return dict(result, status='needs-attention', reason='Bridge hash mismatch; fixed file unchanged',
                    fixedBackup=fixed_backup, url=url, sha256=sha)
    if managed:
        try:
            host.call('replacePlanFile', root=profile['hostingRoot'], environment=profile['environment'],
                      data=base64.b64encode(data).decode(), sha256=sha, expected=fixed_before, backup=fixed_backup)
        except Exception:
            # A lost SSH response can follow a successful replace. Reconcile from disk before undoing the Bridge.
            state = host.call('hash', path=fixed)['sha256']
            if state == fixed_before and state != sha:
                remote.call('restorePlanOverride', profile=profile, expected=result['after'], backup=result['backup'],
                            previousSource=result['previousSource'])
                raise ValueError('固定套餐文件未更新，已恢复原 Bridge 配置并重启')
            if state != sha:
                raise ValueError('固定套餐状态已变化，请核对 Bridge 和固定文件；备份：' + fixed_backup)
    else:
        host.call('replaceFile', path=fixed, data=base64.b64encode(data).decode(),
                  sha256=sha, expected=fixed_before)
    progress('public')
    checks = {u: check_health(u, sha) for u in profile['fixedUrls']}
    return dict(result, snapshot=snapshot, url=url, sha256=sha, fixedBackup=fixed_backup,
                fixedUrls=checks, activated=True, status='completed' if checks and all(checks.values()) else 'needs-attention',
                regression='external')


def perform(request):
    profile = request['profile']
    action = request['action']
    if profile.get('environment') not in ('test', 'production'):
        raise ValueError('Choose test or production environment')
    passwords = request.get('sessionPasswords', {})
    def connection(slot):
        config = profile[slot]
        return Remote(config, passwords.get(slot), passwords.get(slot + 'Sudo'))
    official = profile.get('preset') == 'cppetProduction'
    if official and (profile['environment'] != 'production' or profile['ssh'].get('host') != '129.226.55.28'
                     or profile['baseUrl'].rstrip('/') not in ('https://pet365.net', 'https://www.pet365.net')):
        raise ValueError('CPPetClient 正式服配置与服务器或域名不匹配')
    if action == 'build':
        project = Path(profile['projectRoot']).expanduser().resolve()
        if not (project / 'script/build_web_release.py').is_file() and (project / 'CPPetClient/script/build_web_release.py').is_file():
            project = project / 'CPPetClient'
        script = project / 'script/build_web_release.py'
        if not script.is_file():
            raise ValueError('projectRoot must be the Flutter project containing script/build_web_release.py')
        args = [profile.get('python', 'python3'), str(script), '--project-root', str(project),
                '--env', 'production' if profile['environment'] == 'production' else 'development',
                '--dart-define-from-file', str(project / 'config' / (
                    'web.production.defines.json' if profile['environment'] == 'production' else 'web.test.defines.json'))]
        if profile['environment'] == 'production':
            baseline = json.loads(fetch(profile['baseUrl'].rstrip('/') + '/version.json'))
            prepare = args + ['--prepare-production-version', '--baseline-web-version', baseline['version'],
                              '--baseline-web-build-number', str(baseline['build_number']),
                              '--web-version-config', str(project / 'config/web.version.json'),
                              '--version-state-dir', str(project / 'build/releases/production-versions')]
            for value in profile.get('publishedWebVersions', []):
                prepare += ['--baseline-web-version', str(value)]
            for value in profile.get('publishedWebBuildNumbers', []):
                prepare += ['--baseline-web-build-number', str(value)]
            version = json.loads(run(prepare, cwd=project, timeout=90))
            args += ['--web-version-config', version['buildConfig']]
        # --no-pub 必须复用生成当前依赖缓存的 SDK。旧 profile 可能保存了上次安装的 Flutter。
        flutter = profile.get('flutter') or 'flutter'
        package_config = project / '.dart_tool/package_config.json'
        if package_config.is_file():
            from urllib.parse import unquote, urlsplit
            sdk = urlsplit(json.loads(package_config.read_text()).get('flutterRoot', ''))
            if sdk.scheme == 'file' and not sdk.netloc:
                executable = Path(unquote(sdk.path)) / 'bin/flutter'
                if executable.is_file() and os.access(executable, os.X_OK):
                    flutter = str(executable)
        args += ['--flutter', flutter]
        env = dict(os.environ, PATH=os.pathsep.join(filter(None, (
            os.environ.get('PATH'), '/opt/homebrew/bin', '/usr/local/bin'))))
        output = run(args, cwd=project, timeout=1800, env=env).decode('utf-8', errors='replace')
        # Flutter logs precede the final JSON payload.
        decoder = json.JSONDecoder()
        for i in reversed([i for i, c in enumerate(output) if c == '{']):
            try:
                result, _ = decoder.raw_decode(output[i:])
                if 'releaseDirectory' in result:
                    return result
            except ValueError:
                pass
        raise ValueError('Build completed without a recognized release manifest')
    remote = connection('ssh')
    if action in SUBSCRIPTION_ACTIONS:
        managed_profile = cppet_plans_profile(profile)
        if managed_profile:
            profile = managed_profile
        if action == 'dropinHash':
            return remote.call('hash', path=profile['bridgeDropin'])
        host = (connection('hostingSsh') if profile.get('hostingSsh') and
                not (managed_profile and profile['environment'] == 'production') else remote)
        stamp = time.strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:8]
        if managed_profile:
            profile['hostingRoot'] = host.call('planHostingRoot')['root']
        if managed_profile and action != 'uploadSubscription':
            # Both Macs and both SSH sessions coordinate on the formal host, separately per environment.
            lease = dict(environment=profile['environment'], token=stamp)
            host.call('planLease', acquire=True, **lease)
            try:
                return subscription_action(request, profile, remote, host, True, stamp)
            finally:
                host.call('planLease', acquire=False, **lease)
        return subscription_action(request, profile, remote, host, bool(managed_profile), stamp)
    paths = {}
    if official and action != 'connect':
        paths = remote.call('productionPaths')
        if action == 'readProductionPaths':
            return dict(deploymentPaths=paths)
        profile = dict(profile, **paths)
        request = dict(request, profile=profile)
    stamp = time.strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:8]
    if action in ('previewFull', 'publishFull'):
        result = full_action(request, remote)
        return dict(result, deploymentPaths=paths) if official else result
    if action == 'listBackups':
        progress('inventory')
        return remote.call('backups', profile=profile)
    if action == 'createFullBackup':
        return remote.call('fullSnapshot', profile=profile)
    if action == 'restoreBackup':
        kind = request['kind']
        verify_public = request.get('verifyPublicResources', True) is not False
        site_url = https(profile['baseUrl']) if kind != 'bridge' and verify_public else None
        health_url = https(profile['healthUrl']) if kind in ('bridge', 'full') else None
        progress('validate')
        result = remote.call('restore', profile=profile, kind=kind, name=request['name'],
                             revision=request['revision'])
        if health_url:
            progress('health')
            if check_health(health_url):
                result['health'] = 'HTTP success'
            else:
                result.update(status='needs-attention', health='Bridge 健康检查未通过')
        if kind != 'bridge':
            hashes = result.pop('publicHashes')
            if site_url:
                verify_public_files(result, site_url, hashes)
            else:
                result['publicVerification'] = 'skipped'
        return result
    if action == 'connect':
        return remote.call('probe')
    if action == 'inspect':
        return remote.call('inspect', path=request['path'], roots=profile.get('readRoots', []))
    if action == 'previewFileHashes':
        files = request['files']
        if not isinstance(files, dict) or not files or any(
                relative(name) != name or not re.fullmatch(r'[0-9a-f]{64}', sha)
                for name, sha in files.items()):
            raise ValueError('静态包文件摘要无效')
        result = remote.call('static', root=profile['staticRoot'], stage='/unused',
                             backup=profile['backupRoot'] + '/dry-run', files=files, dryRun=True)
        return dict(result, deploymentPaths=paths) if official else result
    if action == 'previewProductionBridge' and official:
        data = bridge_candidate(request['localPath'], 'production', request.get('packageSHA256'))
        return dict(remote.call('productionBridgePreview', profile=profile, data=base64.b64encode(data).decode()),
                    deploymentPaths=paths)
    if action == 'bridgeHash':
        return remote.call('hash', path=profile['bridgeFile'])
    if action in ('previewStatic', 'publishStatic'):
        progress('prepare')
        protected = DEFAULT_PROTECTED | set(profile.get('protectedPaths', []))
        root, files = web_files(request['localPath'], protected)
        if official and any(protected_file(name, profile) for name in files):
            raise ValueError('正式静态包包含受保护的站点文件')
        info = json.loads((root.parent / 'build-info.json').read_bytes())
        env = 'production' if profile['environment'] == 'production' else 'development'
        if info.get('webEnv') != env:
            raise ValueError('Candidate environment differs from target')
        target = request.get('releaseTarget')
        if target is not None:
            actual = info.get('releaseTarget', info.get('webEnv'))
            if actual == 'test':
                actual = 'development'
            if actual != target:
                raise ValueError(f'发布范围不匹配：当前 {target}，构建目录 {actual}')
        main_js = relative(info['startup']['mainJsPath'])
        if files.get(main_js) != info['mainJsSHA256']:
            raise ValueError('Main JS does not match release manifest')
        local_version = json.loads((root / 'version.json').read_bytes())
        if (local_version.get('version') != info['webAppVersion'] or
                int(local_version.get('build_number', -1)) != int(info['webBuildNumber'])):
            raise ValueError('Version metadata is inconsistent')
        candidate = digest(json.dumps(files, sort_keys=True).encode())
        if official:
            candidate = digest(json.dumps([candidate, paths], sort_keys=True).encode())
        if action == 'previewStatic':
            preview = remote.call('static', root=profile['staticRoot'],
                                  backup=profile['backupRoot'] + '/dry-run', files=files, dryRun=True)
            return dict(preview, candidate=candidate, buildInfo=info, **({'deploymentPaths': paths} if official else {}))
        if candidate != request.get('expected'):
            raise ValueError('Candidate changed; run preview again')
        if profile['environment'] == 'production':
            live = json.loads(fetch(profile['baseUrl'].rstrip('/') + '/version.json'))
            version_tuple = lambda v: tuple(int(n) for n in v.split('.'))
            if (version_tuple(local_version['version']) <= version_tuple(live['version']) or
                    int(local_version['build_number']) <= int(live['build_number'])):
                raise ValueError('Production candidate must be newer than live version/build')
        # Compare the protected public subscription response across static-only publication.
        plans_url = profile['baseUrl'].rstrip('/') + '/__cppet/config/subscription-plans'
        progress('baseline')
        before = digest(fetch(plans_url))
        stage = absolute(profile['backupRoot']) + '/stage-' + stamp
        packed = io.BytesIO()
        with tarfile.open(fileobj=packed, mode='w:gz') as tar:
            for name in counted('pack', files):
                tar.add(root / name, arcname=name, recursive=False)
        progress('send')
        remote.call('stage', path=stage, data=base64.b64encode(packed.getvalue()).decode())
        result = remote.call('static', root=profile['staticRoot'], stage=stage,
                             backup=profile['backupRoot'] + '/static-' + stamp + '.tgz', files=files,
                             **({'productionSite': paths['staticRoot'], 'version': local_version} if official else {}))
        result['candidate'] = candidate
        result['regression'] = 'external'
        progress('plans')
        try:
            result['subscriptionUnchanged'] = before == digest(fetch(plans_url))
        except Exception:
            result['subscriptionUnchanged'] = None
        if result['subscriptionUnchanged'] is not True:
            result.update(status='needs-attention', reason='源站写入已完成，套餐配置未通过校验')
        if request.get('verifyPublicResources', True) is False:
            result['publicVerification'] = 'skipped'
        else:
            verify_public_files(result, profile['baseUrl'],
                                {n: files[n] for n in ('index.html', 'flutter_bootstrap.js', main_js)}, local_version)
        return result
    if action in ('updateBridge', 'restartBridge'):
        https(profile['healthUrl'])
        if action == 'updateBridge':
            data = bridge_candidate(request['localPath'], request.get('releaseTarget') or
                                    ('production' if profile['environment'] == 'production' else 'development'), request.get('packageSHA256'))
            review = request.get('bridgePreview', {})
            if official and (review.get('deploymentPaths') != paths or review.get('candidateBridgeSHA256') != digest(data)):
                raise ValueError('正式 Bridge 候选或部署路径已变化，请重新确认')
            progress('send')
            result = remote.call('bridge', profile=profile, expected=request['expected'],
                                 data=base64.b64encode(data).decode(),
                                 backup=profile['backupRoot'] + '/bridge-' + stamp + '.py', **({'plans': review['plans']} if official else {}))
        else:
            progress('restart')
            result = remote.call('restart', profile=profile)
        progress('health')
        if check_health(profile['healthUrl']):
            return dict(result, health='HTTP success', regression='external')
        return dict(result, status='needs-attention', health='HTTP check failed; inspect server before retry',
                    regression='external')
    raise ValueError('Unknown action')


if __name__ == '__main__':
    try:
        payload = json.load(sys.stdin)
        report_progress = payload.pop('progress', False) is True
        value = worker(payload) if '--worker' in sys.argv else main(payload)
        print(json.dumps({'ok': True, 'result': value}, ensure_ascii=False))
    except Exception as error:
        # Errors are deliberately summarized; never echo subprocess output or full config.
        message = str(error) if isinstance(error, ValueError) else type(error).__name__
        print(json.dumps({'ok': False, 'error': message}, ensure_ascii=False))
        sys.exit(0 if '--worker' in sys.argv else 1)

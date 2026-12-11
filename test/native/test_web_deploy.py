"""Offline deployment safety tests. No SSH, server or business requests."""
import asyncio
import base64
import importlib.util
import io
import json
import os
import subprocess
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2] / 'assets/web_deploy/xw_web_deploy.py'
spec = importlib.util.spec_from_file_location('deploy', SOURCE)
deploy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(deploy)


class DeploymentTests(unittest.TestCase):
    def test_forward_publish_compares_build_within_same_web_version(self):
        live = {'version': '1.0.9', 'build_number': '20'}
        deploy.check_forward('1.0.9', 21, live)
        deploy.check_forward('1.1.0', 8, live)
        for version, build in [('1.0.9', 20), ('1.0.9', 19), ('1.0.8', 99)]:
            with self.assertRaisesRegex(ValueError, '必须高于'):
                deploy.check_forward(version, build, live)

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def write(self, name, data=b'old'):
        p = self.root / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)
        return p

    def configure_site(self):
        site = self.root / 'live'
        for name in ['index.html', 'flutter_bootstrap.js', 'version.json', 'assets/AssetManifest.bin', 'main.old.js']:
            self.write('live/' + name, ('old ' + name).encode())
        self.write('live/subscription-configs/current.json', b'current')
        self.write('live/pet365_subscribe.json.br', b'current')
        self.write('live/legal.html', b'independent')
        self.write('backups/bridge-20261210-100000-11223344.py', b'print("old")')
        program = self.write('bridge.py', b'print("live")')
        return dict(environment='test', ssh={}, staticRoot=str(site), bridgeFile=str(program),
                    backupRoot=str(self.root / 'backups'), protectedPaths=['legal.html'],
                    healthUrl='https://test.invalid/health', baseUrl='https://test.invalid')

    def restore_args(self, profile, row):
        return dict(operation='restore', profile=profile, **{k:row[k] for k in ('name','revision','kind')})

    def full_package(self, target='development', *, stamp='20261210-100000', corrupt=False):
        import zipfile
        bridge = b'print("release")'
        main = b'new script'
        frontend = dict(releaseTarget=target, webEnv='production' if target == 'production' else 'development',
                        mode='release', webAppVersion='1.0.9', webBuildNumber=8, mainJsSHA256=deploy.digest(main),
                        startup=dict(mainJsPath='main.a.js'))
        files = {'backend/script/web_dev_server.py': bridge, 'web/index.html': b'new index',
                 'web/flutter_bootstrap.js': b'new bootstrap', 'web/assets/AssetManifest.bin': b'm',
                 'web/main.a.js': main, 'web/version.json': b'{"version":"1.0.9","build_number":"8"}',
                 'release.json': json.dumps(dict(scope='full', releaseTarget=target, formatVersion=1,
                     frontend=frontend, backendSHA256=deploy.digest(bridge))).encode()}
        sums = ''.join(deploy.digest(v) + '  ' + n + '\n' for n, v in files.items())
        path = self.root / ('cppet-web-server-' + target + '-' + stamp + '.zip')
        with zipfile.ZipFile(path, 'w') as z:
            for name, value in files.items():
                z.writestr(name, value)
            z.writestr('checksums.sha256', sums if not corrupt else sums.replace(deploy.digest(main), '0' * 64))
        return path

    def full_request(self):
        profile = self.configure_site()
        client = patch.object(deploy, 'Remote').start()
        self.addCleanup(patch.stopall)
        client.return_value.call.side_effect = lambda op, **args: deploy.worker(dict(operation=op, **args))
        return dict(profile=profile, artifactsDir=str(self.root), releaseTarget='development',
                    verifyPublicResources=False, includeBackupInventory=False)

    def test_cppet_production_finds_the_active_vhost_root_and_rejects_ambiguity(self):
        section = ('# configuration file /etc/nginx/conf.d/pet365.net.conf:\n'
                   'server { server_name pet365.net www.pet365.net; root /unused; '
                   'location / { root /srv/cppet/releases/web9; } location /.well-known { root /acme; } }\n')
        with patch.object(deploy, 'run', return_value=section.encode()):
            self.assertEqual(deploy.production_site(), Path('/srv/cppet/releases/web9'))
        with patch.object(deploy, 'run', return_value=(section + section.replace('web9', 'web10')).encode()):
            with self.assertRaisesRegex(ValueError, '唯一'):
                deploy.production_site()

    def test_cppet_production_full_preview_publish_and_restore_on_an_isolated_site(self):
        req = self.full_request()
        profile = req['profile']
        profile.update(preset='cppetProduction', environment='production', baseUrl='https://pet365.net',
                       ssh={'host': '129.226.55.28'})
        req.update(releaseTarget='production', localPath=str(self.full_package('production')))
        paths = {key: profile[key] for key in ('staticRoot', 'bridgeFile')}
        plans = dict(source='pinned', sha256=deploy.digest(b'plans'))
        self.write('live/version.json', b'{"version":"1.0.8","build_number":7}')
        with patch.object(deploy, 'production_paths', return_value=paths) as discover, \
                patch.object(deploy, 'production_plans', return_value=plans) as current, \
                patch.object(deploy, 'restart') as restart, patch.object(deploy, 'check_health', return_value=True):
            preview = deploy.main(dict(req, action='previewFull'))
            self.assertEqual(preview['deploymentPaths'], paths)
            self.assertIn('Bridge SHA-256', preview['bridgeReview'])
            publish = dict(req, action='publishFull', expected=preview['candidate'])
            current.return_value = dict(source='changed', sha256=plans['sha256'])
            with self.assertRaisesRegex(ValueError, '重新预览'):
                deploy.main(publish)
            restart.assert_not_called()
            current.return_value = plans
            result = deploy.main(publish)
            restart.assert_called_once()
            self.assertEqual((self.root/'live/index.html').read_bytes(), b'new index')
            self.assertEqual((self.root/'bridge.py').read_bytes(), b'print("release")')
            row = deploy.backup_row(profile, Path(result['backup']))
            self.assertEqual(row['kind'], 'full')
            deploy.worker(self.restore_args(profile, row))
            self.assertEqual((self.root/'live/index.html').read_bytes(), b'old index.html')
            self.assertEqual((self.root/'bridge.py').read_bytes(), b'print("live")')
            self.assertEqual((self.root/'live/subscription-configs/current.json').read_bytes(), b'current')
            discover.side_effect = [paths, dict(paths, bridgeFile='/changed')]
            with self.assertRaisesRegex(ValueError, '实际部署目录'):
                deploy.main(publish)

    def test_cppet_production_accepts_its_bridge_zip_and_binds_review_to_bytes(self):
        req = self.full_request()
        profile = req['profile']
        profile.update(preset='cppetProduction', environment='production', baseUrl='https://pet365.net',
                       ssh={'host':'129.226.55.28'})
        data = b'route = "/api/new"'
        sha = deploy.digest(data)
        path = self.root/'bridge.zip'
        with deploy.zipfile.ZipFile(path, 'w') as bundle:
            bundle.writestr('release.json', json.dumps(dict(formatVersion=1, scope='bridge',
                            releaseTarget='production', backendSHA256=sha)))
            bundle.writestr(deploy.BRIDGE_MEMBER, data)
            bundle.writestr('checksums.sha256', sha+'  '+deploy.BRIDGE_MEMBER+'\n')
        with self.assertRaisesRegex(ValueError, '环境'):
            deploy.bridge_candidate(path, 'development')
        paths = {key: profile[key] for key in ('staticRoot', 'bridgeFile')}
        with patch.object(deploy, 'production_paths', return_value=paths), \
                patch.object(deploy, 'production_plans', return_value={'source':'x','sha256':'y'}), \
                patch.object(deploy, 'restart') as restart, patch.object(deploy, 'check_health', return_value=True):
            args = dict(profile=profile, localPath=str(path), releaseTarget='production', includeBackupInventory=False)
            preview = deploy.main(dict(args, action='previewProductionBridge'))
            self.assertIn('/api/new', preview['bridgeReview'])
            request = dict(args, action='updateBridge', expected=preview['sha256'], bridgePreview=preview)
            with self.assertRaisesRegex(ValueError, '构建摘要不一致'):
                deploy.main(dict(request, packageSHA256='incorrect'))
            restart.assert_not_called()
            deploy.main(request)
            restart.assert_called_once()
            self.assertEqual(Path(profile['bridgeFile']).read_bytes(), data)

    def test_official_production_preset_rejects_test_host_before_ssh(self):
        with patch.object(deploy, 'Remote') as ssh:
            with self.assertRaisesRegex(ValueError, '正式服配置'):
                deploy.main(dict(action='connect', profile=dict(preset='cppetProduction', environment='production',
                            ssh={'host':'43.173.75.135'}, baseUrl='https://pet365.net')))
            ssh.assert_not_called()

    def test_joint_release_pins_archive_and_restores_the_pair_from_one_backup(self):
        req = self.full_request()
        self.full_package(stamp='20261210-090000')
        package = self.full_package()
        self.full_package('pre', stamp='20261210-110000')
        preview = deploy.main(dict(req, action='previewFull'))
        self.assertEqual(preview['archive'], str(package.resolve()))
        self.assertTrue(preview['bridgeChanged'])
        req.update(expected=preview['candidate'], localPath=preview['archive'], packageSHA256=preview['sha256'])
        self.write('live/index.html.br', b'stale')
        with self.assertRaisesRegex(ValueError, '重新预览'):
            deploy.main(dict(req, action='publishFull'))
        req['expected'] = deploy.main(dict(req, action='previewFull'))['candidate']
        with patch.object(deploy, 'restart') as restart, patch.object(deploy, 'check_health', return_value=True):
            result = deploy.main(dict(req, action='publishFull'))
            restart.assert_called_once()
            self.assertEqual(result['publicVerification'], 'skipped')
            self.assertEqual((self.root/'bridge.py').read_bytes(), b'print("release")')
            self.assertEqual((self.root/'live/index.html').read_bytes(), b'new index')
            self.assertFalse((self.root/'live/index.html.br').exists())
            self.assertEqual((self.root/'live/subscription-configs/current.json').read_bytes(), b'current')
            row = deploy.backup_row(req['profile'], Path(result['backup']))
            self.assertEqual(row['kind'], 'full')
            self.assertNotIn('backups', result)
            deploy.worker(self.restore_args(req['profile'], row))
            self.assertEqual((self.root/'bridge.py').read_bytes(), b'print("live")')
            self.assertEqual((self.root/'live/index.html').read_bytes(), b'old index.html')
            self.assertEqual((self.root/'live/index.html.br').read_bytes(), b'stale')

    def test_joint_release_undoes_both_components_after_failed_health(self):
        req = self.full_request()
        self.full_package()
        preview = deploy.main(dict(req, action='previewFull'))
        with patch.object(deploy, 'restart') as restart, patch.object(deploy, 'check_health', return_value=False):
            with self.assertRaisesRegex(ValueError, '整站恢复点'):
                deploy.main(dict(req, action='publishFull', expected=preview['candidate']))
            self.assertEqual(restart.call_count, 2)
        self.assertFalse((self.root/'live/main.a.js').exists())
        self.assertEqual((self.root/'bridge.py').read_bytes(), b'print("live")')
        self.assertEqual((self.root/'live/index.html').read_bytes(), b'old index.html')
        self.assertEqual(len(list((self.root/'backups').glob('full-*.zip'))), 1)

    def test_joint_release_rejects_wrong_scope_environment_digest_and_production_downgrade(self):
        import zipfile
        req = self.full_request()
        wrong = self.full_package('pre')
        with self.assertRaisesRegex(ValueError, '环境'):
            deploy.main(dict(req, action='previewFull', localPath=str(wrong)))
        invalid = self.full_package(corrupt=True)
        with self.assertRaisesRegex(ValueError, '校验失败'):
            deploy.main(dict(req, action='previewFull', localPath=str(invalid)))
        with zipfile.ZipFile(invalid, 'w') as z:
            z.writestr('web/index.html', b'just static')
        with self.assertRaisesRegex(ValueError, '整站发布 ZIP'):
            deploy.main(dict(req, action='previewFull', localPath=str(invalid)))
        req.update(releaseTarget='production')
        req['profile']['environment'] = 'production'
        self.full_package('production')
        self.write('live/version.json', b'{"version":"1.0.9","build_number":"8"}')
        preview = deploy.main(dict(req, action='previewFull'))
        with self.assertRaisesRegex(ValueError, '必须高于'):
            deploy.main(dict(req, action='publishFull', expected=preview['candidate']))
        self.assertFalse(list((self.root/'backups').glob('full-*.zip')))

    def test_publish_lists_real_backups_and_archive_rollback_restores_original_bytes(self):
        profile = self.configure_site()
        live = Path(profile['staticRoot'])
        web = self.root / 'release/web'
        for name, data in [('index.html', b'new index'), ('main.a.js', b'new main'),
                           ('version.json', b'{"version":"1.0.9","build_number":8}'),
                           ('flutter_bootstrap.js', b'bootstrap'), ('index.html.br', b'new compressed'),
                           ('assets/AssetManifest.bin', b'm')]:
            self.write('release/web/' + name, data)
        self.write('release/build-info.json', json.dumps(dict(webEnv='development', webAppVersion='1.0.9',
                   webBuildNumber=8, mainJsSHA256=deploy.digest(b'new main'), startup=dict(mainJsPath='main.a.js'))).encode())
        class LocalRemote:
            def __init__(self, *args): pass
            def call(self, op, **values): return deploy.worker(dict(operation=op, **values))
        def fetch(url):
            name = url.rsplit('/', 1)[1]
            return b'plans' if name == 'subscription-plans' else (live / name).read_bytes()
        with patch.object(deploy, 'Remote', LocalRemote), patch.object(deploy, 'fetch', side_effect=fetch):
            req = dict(profile=profile, localPath=str(web))
            preview = deploy.main(dict(req, action='previewStatic'))
            result = deploy.main(dict(req, action='publishStatic', expected=preview['candidate']))
            self.assertEqual([r['kind'] for r in sorted(result['backups'], key=lambda r:r['kind'])], ['bridge','static'])
            backup = next(r for r in result['backups'] if r['kind'] == 'static')
            for name in ['subscription-configs/current.json', 'pet365_subscribe.json.br', 'legal.html']:
                (live / name).write_bytes(b'new independent')
            result = deploy.main(dict(self.restore_args(profile, backup), action='restoreBackup'))
            self.assertEqual((live / 'index.html').read_bytes(), b'old index.html')
            self.assertFalse((live / 'index.html.br').exists())
            self.assertTrue((live / 'main.a.js').is_file())
            self.assertTrue(all(result['publicAssets'].values()))
            self.assertTrue(Path(result['backup']).is_file())
            self.assertEqual(len(result['backups']), 3)
            for name in ['subscription-configs/current.json', 'pet365_subscribe.json.br', 'legal.html']:
                self.assertEqual((live / name).read_bytes(), b'new independent')
            with patch.object(deploy, 'fetch', side_effect=OSError):
                result = deploy.main(dict(self.restore_args(profile, backup), action='restoreBackup'))
            self.assertEqual(result['status'], 'needs-attention')
            self.assertTrue(result['backups'])

            with patch.object(deploy, 'fetch', return_value=b'plans') as public:
                result = deploy.main(dict(req, action='publishStatic', expected=preview['candidate'],
                                          verifyPublicResources=False))
                self.assertEqual(result['publicVerification'], 'skipped')
                self.assertNotIn('publicAssets', result)
                self.assertTrue(result['subscriptionUnchanged'])
                self.assertEqual([call.args[0].split('/')[-1] for call in public.call_args_list],
                                 ['subscription-plans', 'subscription-plans'])

    def test_full_backup_and_restore_keep_the_two_components_together(self):
        profile = self.configure_site()
        site = Path(profile['staticRoot'])
        bridge = Path(profile['bridgeFile'])
        def local(op, **values):
            return deploy.worker(dict(operation=op, **values))
        with patch.object(deploy, 'Remote') as remote:
            remote.return_value.call.side_effect = local
            result = deploy.main(dict(action='createFullBackup', profile=profile))
            snapshot = next(row for row in result['backups'] if row['kind'] == 'full')
            self.assertEqual(result['backup'], snapshot['path'])
            (site / 'index.html').write_bytes(b'new page')
            (site / 'legal.html').write_bytes(b'independent')
            bridge.write_bytes(b'print("new bridge")')
            request = dict(self.restore_args(profile, snapshot), action='restoreBackup', verifyPublicResources=False)
            with patch.object(deploy, 'restart'), patch.object(deploy, 'check_health', return_value=True) as health, \
                    patch.object(deploy, 'fetch', side_effect=AssertionError('skip public resources')):
                restored = deploy.main(request)
                self.assertEqual(restored['publicVerification'], 'skipped')
                self.assertEqual(restored['health'], 'HTTP success')
                health.assert_called_once_with(profile['healthUrl'])
                self.assertEqual((site / 'index.html').read_bytes(), b'old index.html')
                self.assertEqual((site / 'legal.html').read_bytes(), b'independent')
                self.assertEqual(bridge.read_bytes(), b'print("live")')
                pre_restore = next(row for row in restored['backups'] if row['path'] == restored['backup'])
                deploy.worker(self.restore_args(profile, pre_restore))
                self.assertEqual((site / 'index.html').read_bytes(), b'new page')
                self.assertEqual(bridge.read_bytes(), b'print("new bridge")')
            with patch.object(deploy, 'restart', side_effect=[ValueError('restart failed'), None]):
                with self.assertRaisesRegex(ValueError, 'restart failed'):
                    deploy.worker(self.restore_args(profile, snapshot))
            self.assertEqual((site / 'index.html').read_bytes(), b'new page')
            self.assertEqual(bridge.read_bytes(), b'print("new bridge")')

    def test_full_backup_rejects_unpaired_damaged_and_other_targets(self):
        profile = self.configure_site()
        path = Path(deploy.worker(dict(operation='fullSnapshot', profile=profile))['backup'])
        other = dict(profile, environment='production')
        self.assertFalse(any(row['kind']=='full' for row in deploy.inventory(other)))
        with deploy.zipfile.ZipFile(path) as bundle:
            manifest = bundle.read('manifest.json')
            static = bundle.read('static.tgz')
        with deploy.zipfile.ZipFile(path, 'w') as bundle:
            bundle.writestr('manifest.json', manifest)
            bundle.writestr('static.tgz', static)
        self.assertFalse(any(row['kind']=='full' for row in deploy.inventory(profile)))
        with deploy.zipfile.ZipFile(path, 'a') as bundle:
            bundle.writestr('bridge.py', b'print("damaged")')
        row = next(row for row in deploy.inventory(profile) if row['kind']=='full')
        with patch.object(deploy, 'restart') as restart, self.assertRaisesRegex(ValueError, '校验失败'):
            deploy.worker(self.restore_args(profile, row))
        restart.assert_not_called()
        self.assertEqual(Path(profile['bridgeFile']).read_bytes(), b'print("live")')

    def test_bridge_restore_rechecks_selection_and_restart_failure_recovers(self):
        profile = self.configure_site()
        row, = deploy.inventory(profile)
        args = self.restore_args(profile, row)
        for change in [dict(name='../' + row['name']), dict(kind='static'), dict(revision='outdated')]:
            with self.assertRaises(ValueError): deploy.worker(dict(args, **change))
        p = Path(profile['bridgeFile'])
        with patch.object(deploy, 'restart', side_effect=[ValueError('restart failed'), None]) as restart:
            with self.assertRaisesRegex(ValueError, 'restart failed'): deploy.worker(args)
            self.assertEqual(restart.call_count, 2)
        self.assertEqual(p.read_bytes(), b'print("live")')
        with patch.object(deploy, 'restart') as restart:
            result = deploy.worker(args)
            restart.assert_called_once()
        self.assertEqual(p.read_bytes(), b'print("old")')
        self.assertEqual(Path(result['backup']).read_bytes(), b'print("live")')

    def test_inventory_scope_symlinks_manual_and_legacy_archive(self):
        profile = self.configure_site()
        live = Path(profile['staticRoot'])
        root = Path(profile['backupRoot'])
        (root/'bridge-20261210-120000-12341234.py').symlink_to(profile['bridgeFile'])
        self.write('backups/subscription-20261210-100000-12341234.conf')
        self.write('backups/stage-1234/log')
        legacy = root/'static-web.bak-20261209123000-deadbeef.tgz'
        with tarfile.open(legacy,'w:gz') as tar: tar.add(live, arcname='static-web')
        record = dict(site=str(live.resolve()), releaseTarget='development', before={'index.html':deploy.digest(b'old')},
                      after={'index.html':deploy.digest(b'old index.html')})
        manual = 'backups/static-web.bak-manual-current/'
        self.write(manual+'rollback.json',json.dumps(record).encode())
        self.write(manual+'verified')
        self.write(manual+'web/index.html')
        self.write('backups/static-web.bak-manual-other/verified')
        self.write('backups/static-web.bak-manual-other/rollback.json',json.dumps(dict(record,site='other')).encode())
        rows = deploy.inventory(profile)
        self.assertEqual(len(rows),3)
        manual_row = next(r for r in rows if r['bytes'] is None)
        deploy.worker(self.restore_args(profile, manual_row))
        self.assertEqual((live/'index.html').read_bytes(), b'old')
        deploy.worker(self.restore_args(profile,next(r for r in rows if r['name']==legacy.name)))
        self.assertEqual((live/'index.html').read_bytes(), b'old index.html')

    def test_restore_preflight_blocks_unsafe_or_incomplete_archive_before_writes(self):
        profile = self.configure_site()
        archive = Path(profile['backupRoot'])/'static-20261210-120000-12341234.tgz'
        with tarfile.open(archive,'w:gz') as tar:
            for name in ['index.html', '../outside']:
                ref = tarfile.TarInfo(name)
                ref.size = 1
                tar.addfile(ref,io.BytesIO(b'x'))
        row = next(r for r in deploy.inventory(profile) if r['kind'] == 'static')
        with self.assertRaises(ValueError): deploy.worker(self.restore_args(profile,row))
        self.assertEqual((Path(profile['staticRoot'])/'index.html').read_bytes(), b'old index.html')
        self.assertFalse((self.root/'outside').exists())

    def test_static_write_failure_restores_the_files_already_replaced(self):
        profile = self.configure_site()
        live = Path(profile['staticRoot'])
        archive = Path(profile['backupRoot']) / 'static-20261210-120000-12341234.tgz'
        with tarfile.open(archive, 'w:gz') as tar:
            tar.add(live, arcname='.')
        for name in ['index.html', 'main.old.js', 'flutter_bootstrap.js', 'index.html.br']:
            (live / name).write_bytes(b'active bytes')
        row = next(row for row in deploy.inventory(profile) if row['kind'] == 'static')
        original = deploy.atomic
        def fail_at_entrypoint(path, data, mode=0o644):
            if path == live.resolve() / 'index.html' and data != b'active bytes':
                raise OSError('fixture failed writing entrypoint')
            original(path, data, mode)
        with patch.object(deploy, 'atomic', side_effect=fail_at_entrypoint):
            with self.assertRaises(OSError):
                deploy.worker(self.restore_args(profile, row))
        for name in ['index.html', 'main.old.js', 'flutter_bootstrap.js', 'index.html.br']:
            self.assertEqual((live / name).read_bytes(), b'active bytes')

    def test_list_failure_does_not_relabel_success_or_repeat_a_write(self):
        profile = self.configure_site()
        with patch.object(deploy, 'perform', return_value={'backup':'saved'}) as perform:
            with patch.object(deploy, 'Remote') as remote:
                remote.return_value.call.side_effect = OSError('offline')
                result = deploy.main(dict(profile=profile, action='updateBridge'))
        self.assertEqual(result['backup'], 'saved')
        self.assertIn('backupsError', result)
        perform.assert_called_once()

    def test_real_stream_reports_byte_counts_and_remote_progress_without_diagnostics(self):
        # Run the actual worker and streaming SSH code against a local shell stand-in.
        import contextlib
        sh = self.write('ssh', b'#!/bin/sh\nexec /bin/sh -c "$1"\n')
        sh.chmod(0o700)
        remote = deploy.Remote(dict(host='local',user='fake',rootLogin=False))
        remote.args = [str(sh)]
        packed = io.BytesIO()
        with tarfile.open(fileobj=packed,mode='w:gz') as tar:
            data = os.urandom(1200000)
            ref = tarfile.TarInfo('file')
            ref.size=len(data)
            tar.addfile(ref,io.BytesIO(data))
        events = io.StringIO()
        with patch.object(deploy,'report_progress',True),contextlib.redirect_stdout(events):
            result = remote.call('stage',path=str(self.root/'stage'),data=base64.b64encode(packed.getvalue()).decode())
        self.assertEqual(result,{'staged':True})
        events = [json.loads(line)['progress'] for line in events.getvalue().splitlines()]
        sends = [event for event in events if event['stage']=='send']
        self.assertGreaterEqual(len(sends),3)
        self.assertEqual(sends[-1]['completed'],sends[-1]['total'])
        self.assertEqual(events[-1],dict(stage='unpack',completed=1,total=1,unit='files'))

    def test_local_build_does_not_require_ssh_and_prefers_project_sdk(self):
        project = self.root / 'CPPetClient'
        self.write('CPPetClient/script/build_web_release.py')
        flutter = self.write('Flutter SDK/bin/flutter')
        flutter.chmod(0o700)
        self.write('CPPetClient/.dart_tool/package_config.json',
                   json.dumps({'flutterRoot': flutter.parents[1].as_uri()}).encode())
        profile = dict(environment='test', projectRoot=str(self.root), flutter='/old/bin/flutter', ssh={})
        with patch.object(deploy, 'run', return_value=b'{"releaseDirectory":"fixture"}') as run:
            self.assertEqual(deploy.main(dict(profile=profile, action='build')), {'releaseDirectory': 'fixture'})
        argv = run.call_args.args[0]
        self.assertIn(str((project / 'script/build_web_release.py').resolve()), argv)
        self.assertEqual(argv[argv.index('--flutter') + 1], str(flutter))

    def test_ssh_options_are_scoped_and_external(self):
        args = deploy.ssh_args({'host': 'test.invalid', 'user': 'deploy', 'port': 2222})
        self.assertIn('StrictHostKeyChecking=no', args)
        self.assertIn('UserKnownHostsFile=/dev/null', args)
        self.assertEqual(args[-1], 'deploy@test.invalid')
        self.assertIn('StrictHostKeyChecking=yes', deploy.ssh_args({
            'host': 'test.invalid', 'user': 'deploy', 'verifyHostKey': True}))
        for host in ('-oProxyCommand=evil', 'host; touch /tmp/bad', ''):
            with self.assertRaises(ValueError):
                deploy.ssh_args({'host': host, 'user': 'deploy'})

    def test_root_login_default_and_opt_out(self):
        config = {'host': 'example.invalid', 'user': 'deploy'}
        with patch.object(deploy, 'run', return_value=b'{"ok": true, "result": {}}') as run:
            deploy.Remote(config).call('probe')
            self.assertTrue(run.call_args.args[0][-1].startswith('sudo -n su - root -c '))
            deploy.Remote(dict(config, rootLogin=False)).call('probe')
            self.assertTrue(run.call_args.args[0][-1].startswith('python3 -c '))

    def test_password_uses_one_shot_local_askpass_not_worker_stdin_or_args(self):
        # Synthetic reply includes shell metacharacters, whitespace and Unicode.
        reply = "  test-$'!密  "
        original_helper = os.environ.get('SSH_ASKPASS')
        config = dict(host='example.invalid', user='deploy', authMode='password', rootLogin=False)
        def fake_ssh(argv, data, timeout, env):
            self.assertIn('PreferredAuthentications=password', argv)
            self.assertIn('BatchMode=no', argv)
            self.assertIn('NumberOfPasswordPrompts=1', argv)
            self.assertEqual(json.loads(data), {'operation': 'probe'})
            self.assertNotIn(reply, repr((argv, env, data)))
            self.helper = Path(env['SSH_ASKPASS'])
            self.assertNotIn(reply, self.helper.read_text())
            self.assertTrue((self.helper.parent / 'reply').is_fifo())
            denied = subprocess.run([self.helper, 'Confirm host?'], env=env, capture_output=True)
            self.assertNotEqual(denied.returncode, 0)
            self.assertFalse(denied.stdout)
            self.assertEqual(subprocess.check_output([self.helper, "deploy@example.invalid's password: "], env=env),
                             reply.encode() + b'\n')
            return b'{"ok":true,"result":{"user":"root"}}'
        with patch.object(deploy, 'run', side_effect=fake_ssh):
            self.assertEqual(deploy.Remote(config, reply).call('probe')['user'], 'root')
        self.assertFalse(self.helper.parent.exists())
        self.assertEqual(os.environ.get('SSH_ASKPASS'), original_helper)

    def test_password_not_used_for_other_hosts_or_retried_on_failure(self):
        with self.assertRaisesRegex(ValueError, '请输入'):
            deploy.Remote(dict(host='other.invalid', user='test', authMode='password')).call('probe')
        with patch.object(deploy, 'run', side_effect=ValueError('SSH 认证失败')) as run:
            with self.assertRaisesRegex(ValueError, 'SSH 认证失败'):
                deploy.Remote(dict(host='test.invalid', user='test', authMode='password', rootLogin=False), 'fake').call('probe')
            run.assert_called_once()
            self.assertFalse(Path(run.call_args.kwargs['env']['SSH_ASKPASS']).exists())

    def test_sudo_handshake_uses_one_command_and_separates_json_from_password(self):
        # Exercise the real pipes and shell quoting, but never invoke SSH or sudo.
        ssh = self.write('ssh', b'#!/bin/sh\nexec /bin/sh -c "$1"\n')
        ssh.chmod(0o700)
        sudo = self.write('sudo', b'''#!/bin/sh
echo called >> "$COUNT"
[ "$1 $2 $4 $5 $6 $7" = "-S -p su - root -c" ] || exit 3
case "$POLICY" in
password|wrong)
  printf %s "$3" >&2
  IFS= read -r reply || exit 4
  if [ "$POLICY" = wrong ]; then
    printf %s "$3" >&2
    exit 1
  fi
  [ "$reply" = '  fake-$!  ' ] || exit 5
  ;;
denied) echo 'sudo: user is not allowed to execute this command' >&2; exit 1;;
esac
exec /bin/sh -c "$8"
''')
        sudo.chmod(0o700)
        payload = json.dumps({'operation': 'test', 'data': 'a' * 200000}).encode()
        for policy in ['password', 'nopasswd', 'wrong', 'denied']:
            with self.subTest(policy=policy):
                count = self.root / ('count-' + policy)
                env = dict(os.environ, PATH=str(self.root) + ':' + os.environ['PATH'],
                           POLICY=policy, COUNT=str(count))
                exchange = deploy.run_sudo([str(ssh)], '/bin/cat', payload, '  fake-$!  ', env)
                if policy in ('password', 'nopasswd'):
                    self.assertEqual(asyncio.run(exchange), payload)
                else:
                    with self.assertRaisesRegex(ValueError, '密码验证失败|未获准'):
                        asyncio.run(exchange)
                self.assertEqual(count.read_text(), 'called\n')

    def test_sudo_credential_is_scoped_to_host_and_not_in_worker_payload(self):
        async def fake_sudo(args, command, data, password, env):
            self.assertEqual(json.loads(data), {'operation': 'probe'})
            self.assertNotIn(password, repr((args, command, data, env)))
            return b'{"ok":true,"result":{}}'
        config = dict(host='test.invalid', user='deploy', authMode='password')
        with patch.object(deploy, 'run_sudo', side_effect=fake_sudo) as sudo:
            deploy.Remote(config, 'fixture-login-secret').call('probe')
            self.assertEqual(sudo.call_args.args[3], 'fixture-login-secret')
            deploy.Remote(config, 'fixture-login-secret', 'fixture-sudo-secret').call('probe')
            self.assertEqual(sudo.call_args.args[3], 'fixture-sudo-secret')
            deploy.Remote(dict(config, authMode='key'), None, 'fixture-key-sudo').call('probe')
            self.assertEqual(sudo.call_args.args[3], 'fixture-key-sudo')

    def test_file_read_scope_and_limits(self):
        p = self.write('read/data.json', b'{"hello": 1}')
        result = deploy.worker({'operation': 'inspect', 'path': str(p), 'roots': [str(p.parent)]})
        self.assertEqual(result['sha256'], deploy.digest(p.read_bytes()))
        with self.assertRaises(ValueError):
            deploy.worker({'operation': 'inspect', 'path': str(p), 'roots': [str(self.root / 'other')]})
        p.write_bytes(b'x' * (1024 * 1024 + 1))
        with self.assertRaises(ValueError):
            deploy.worker({'operation': 'inspect', 'path': str(p), 'roots': [str(p.parent)]})

    def test_path_and_symlink_escape_rejected(self):
        for value in ('../x', '/x', '.', ''):
            with self.assertRaises(ValueError):
                deploy.relative(value)
        safe = self.root / 'safe'
        safe.mkdir()
        (safe / 'link').symlink_to(self.root)
        with self.assertRaises(ValueError):
            deploy.safe_file(str(safe), 'link/escape')

    def test_snapshot_is_immutable(self):
        p = self.write('snap/a.json', b'one')
        def upload(data):
            return deploy.worker({'operation': 'upload', 'path': str(p), 'immutable': True,
                                  'data': base64.b64encode(data).decode(), 'sha256': deploy.digest(data)})
        upload(b'one')
        with self.assertRaises(ValueError):
            upload(b'two')
        self.assertEqual(p.read_bytes(), b'one')

    def test_package_preview_only_compares_validated_hashes(self):
        files = {'index.html': deploy.digest(b'content')}
        profile = {'environment': 'test', 'ssh': {}, 'staticRoot': '/site', 'backupRoot': '/copies'}
        req = {'action': 'previewFileHashes', 'profile': profile, 'files': files}
        with patch.object(deploy, 'Remote') as remote:
            remote.return_value.call.return_value = {'files': 1, 'changed': ['index.html']}
            result = deploy.perform(req)
            self.assertEqual(result['changed'], ['index.html'])
            remote.return_value.call.assert_called_once_with(
                'static', root='/site', stage='/unused', backup='/copies/dry-run', files=files, dryRun=True)
            remote.return_value.call.reset_mock()
            with self.assertRaises(ValueError):
                deploy.perform(dict(req, files={'../index.html': files['index.html']}))
            remote.return_value.call.assert_not_called()

    def test_static_backup_no_delete_and_dry_run(self):
        root = self.root / 'live'
        self.write('live/index.html')
        protected = self.write('live/subscription-configs/active.json')
        self.write('live/main.old.js')
        self.write('stage/index.html', b'new index')
        self.write('stage/main.new.js', b'new js')
        files = {'index.html': deploy.digest(b'new index'), 'main.new.js': deploy.digest(b'new js')}
        args = dict(operation='static', root=str(root), stage=str(self.root / 'stage'), files=files,
                    backup=str(self.root / 'backups/before.tgz'))
        result = deploy.worker(dict(args, dryRun=True))
        self.assertEqual(result['deletions'], 0)
        self.assertEqual((root / 'index.html').read_bytes(), b'old')
        result = deploy.worker(args)
        self.assertTrue(Path(result['backup']).is_file())
        self.assertEqual((root / 'index.html').read_bytes(), b'new index')
        self.assertTrue((root / 'main.old.js').is_file())
        self.assertEqual(protected.read_bytes(), b'old')

    def test_corrupt_stage_never_changes_live(self):
        p = self.write('live/index.html')
        self.write('stage/index.html', b'bad')
        with self.assertRaises(ValueError):
            deploy.worker(dict(operation='static', root=str(p.parent), stage=str(self.root / 'stage'),
                               files={'index.html': deploy.digest(b'expected')},
                               backup=str(self.root / 'backups/before.tgz')))
        self.assertEqual(p.read_bytes(), b'old')

    def test_tar_traversal_rejected(self):
        buffer = io.BytesIO()
        with tarfile.open(fileobj=buffer, mode='w:gz') as tar:
            member = tarfile.TarInfo('../escape')
            member.size = 1
            tar.addfile(member, io.BytesIO(b'x'))
        with self.assertRaises(ValueError):
            deploy.worker(dict(operation='stage', path=str(self.root / 'stage'),
                               data=base64.b64encode(buffer.getvalue()).decode()))

    def test_bridge_compare_and_restart_rollback(self):
        p = self.write('bridge.py', b'print("before")')
        request = dict(operation='bridge', profile={'bridgeFile': str(p)}, expected='wrong',
                       data=base64.b64encode(b'print("after")').decode(),
                       backup=str(self.root / 'backups/before.py'))
        with self.assertRaises(ValueError):
            deploy.worker(request)
        request['expected'] = deploy.digest(p.read_bytes())
        with patch.object(deploy, 'restart', side_effect=[ValueError('restart failed'), None]):
            with self.assertRaises(ValueError):
                deploy.worker(request)
        self.assertEqual(p.read_bytes(), b'print("before")')
        self.assertEqual(Path(request['backup']).read_bytes(), p.read_bytes())

    def test_subscription_only_changes_dedicated_line(self):
        data = b'[Service]\nEnvironment="KEEP=value"\nEnvironment="WEB_SUBSCRIPTION_PLANS_URL=https://old.invalid/a.json"\n'
        p = self.write('90-plans.conf', data)
        request = dict(operation='subscription', profile={'bridgeDropin': str(p)},
                       expected=deploy.digest(data), url='https://new.invalid/a.json',
                       backup=str(self.root / 'backups/plans.conf'))
        with patch.object(deploy, 'run'), patch.object(deploy, 'restart'):
            result = deploy.worker(request)
        self.assertEqual(p.read_bytes(), data.replace(b'old.invalid', b'new.invalid'))
        self.assertEqual(Path(result['backup']).read_bytes(), data)

    def cppet_subscription(self, production, *, fail_health=False, fail_replace=False):
        from urllib.parse import urlsplit
        env = 'production' if production else 'test'
        test_identity = {'host':deploy.TEST_HOST}
        prod_identity = {'host':deploy.PRODUCTION_HOST}
        profile = dict(environment=env, baseUrl='https://pet365.net' if production else 'https://testxps2jq.pet365.net',
                       ssh=prod_identity if production else test_identity,
                       preset='cppetProduction' if production else 'cppetTest')
        if not production:
            profile['hostingSsh'] = prod_identity
            profile['hostingRoot'] = '/data/static-web'   # A legacy imported profile
        old = b'old'
        data = b'{"en":{"plans":[{"id":"weekly","price":6.99}]}}'
        plan = self.write('plans.json', data)
        site = self.root / 'hosting'
        backups = self.root / 'prod-backups'
        fixed = self.write('hosting/' + deploy.fixed_plan_name(env), old)
        sidecar = self.write('hosting/' + fixed.name + '.gz', b'old cached variant')
        other = self.write('hosting/' + deploy.fixed_plan_name('test' if production else 'production'), b'other env')
        test_script = self.write('test/start.sh', b'export KEEP=yes\nenv WEB_SUBSCRIPTION_PLANS_URL="https://old.test/1" python3 web_dev_server.py &\n')
        prod_drop = self.write('prod/drop.conf', b'[Service]\nEnvironment=WEB_SUBSCRIPTION_PLANS_URL=https://old.prod/1\n')
        self.write('hosting/subscription-configs/catalog.json', b'{"entries":[{"environment":"test","version":"previous"}]}')
        target = prod_drop if production else test_script
        untouched = test_script if production else prod_drop
        before = {p:p.read_bytes() for p in (target,untouched)}
        operations = []
        class LocalRemote:
            def __init__(self, config, *args):
                self.host = config['host']
            def call(self, operation, **args):
                operations.append((self.host,operation))
                if operation in ('planHostingRoot','planLease','registerPlanSnapshot','uploadPlan','replacePlanFile','backupFile'):
                    assert self.host == deploy.PRODUCTION_HOST
                if operation in ('subscription','restorePlanOverride'):
                    assert self.host == profile['ssh']['host']
                    assert args['profile']['bridgeDropin'] == ('/etc/systemd/system/cppet-bridge.service.d/90-subscription-plans.conf' if production else '/data/cppet/restart.sh')
                    args['profile'] = dict(args['profile'], bridgeDropin=str(target))
                    args['backup'] = str(backups / Path(args['backup']).name)
                if operation == 'hash' and args['path'] in ('/data/cppet/restart.sh','/etc/systemd/system/cppet-bridge.service.d/90-subscription-plans.conf'):
                    assert self.host == profile['ssh']['host']
                    args['path'] = str(target)
                if operation == 'replacePlanFile' and fail_replace:
                    raise ValueError('simulated fixed file failure')
                return deploy.worker(dict(args,operation=operation))
        def runtime(_profile):
            import re
            url = re.search(rb'https://[^"\s]+', target.read_bytes()).group().decode()
            return url, None if production else {'PYTHONPATH': '/baseline/modules'}
        def fetch(url, **kwargs):
            self.assertEqual(urlsplit(url).netloc,'pet365.net')
            return (site / urlsplit(url).path.lstrip('/')).read_bytes()
        def health(url, sha):
            if url.endswith('/__cppet/config/subscription-plans'):
                self.assertEqual(url, profile['baseUrl'] + '/__cppet/config/subscription-plans')
                self.assertIn(('/subscription-configs/' + env + '/selected.json').encode(), target.read_bytes())
                return not fail_health
            return deploy.digest(fetch(url)) == sha
        with patch.object(deploy, 'SUBSCRIPTION_BACKUPS', backups), patch.object(deploy, 'production_site', return_value=site), \
                patch.object(deploy, 'plan_runtime', side_effect=runtime), patch.object(deploy, 'Remote', LocalRemote), patch.object(deploy, 'fetch', side_effect=fetch), \
                patch.object(deploy, 'check_health', side_effect=health), patch.object(deploy,'run'), patch.object(deploy,'restart') as restart:
            request = dict(action='publishSubscription',profile=profile,localPath=str(plan),snapshot='selected.json')
            if fail_replace:
                with self.assertRaisesRegex(ValueError, '已恢复原 Bridge'):
                    deploy.main(request)
            else:
                result = deploy.main(request)
                self.assertEqual(result['status'],'needs-attention' if fail_health else 'completed')
                self.assertEqual(Path(result['fixedBackup']).read_bytes(),old)
            self.assertEqual(restart.call_count,2 if fail_health or fail_replace else 1)
            for call in restart.call_args_list:
                self.assertEqual(call.args[0]['environment'],env)
                self.assertEqual(call.kwargs['env'],None if production else {'PYTHONPATH': '/baseline/modules'})
        self.assertEqual(fixed.read_bytes(), old if fail_health or fail_replace else data)
        self.assertEqual(sidecar.exists(),fail_health or fail_replace)
        if fail_health or fail_replace:
            self.assertEqual(target.read_bytes(),before[target])
        self.assertEqual(other.read_bytes(),b'other env')
        self.assertEqual(untouched.read_bytes(),before[untouched])
        catalog = json.loads((site/'subscription-configs/catalog.json').read_bytes())
        self.assertEqual([v['version'] for v in catalog['entries']],['previous','selected'])
        self.assertFalse(list(backups.glob('*.active')))

    def test_cppet_plans_test_uses_formal_host_and_only_test_bridge(self):
        self.cppet_subscription(False)

    def test_cppet_plans_production_uses_formal_host_and_only_production_bridge(self):
        self.cppet_subscription(True)

    def test_cppet_plans_restores_test_override_on_failed_bridge_check(self):
        self.cppet_subscription(False,fail_health=True)

    def test_cppet_plans_restores_production_override_on_failed_fixed_update(self):
        self.cppet_subscription(True,fail_replace=True)

    def test_cppet_plans_refuses_wrong_host_and_overlapping_activation(self):
        with self.assertRaisesRegex(ValueError,'托管连接'):
            deploy.cppet_plans_profile(dict(environment='test', ssh={'host':deploy.TEST_HOST},
                baseUrl='https://testxps2jq.pet365.net', hostingSsh={'host':deploy.TEST_HOST}))
        with patch.object(deploy, 'SUBSCRIPTION_BACKUPS',self.root):
            args=dict(operation='planLease', acquire=True, environment='test', token='a')
            deploy.worker(args)
            with self.assertRaisesRegex(ValueError,'正在进行'):
                deploy.worker(dict(args,token='b'))
            deploy.worker(dict(args,acquire=False))
            deploy.worker(dict(args,token='b'))

    def test_plan_validation(self):
        source = {'en': {'plans': [{'id': 'weekly', 'price': 1, 'periodCount': 1}]}}
        self.assertEqual(deploy.validate_plans(json.dumps(source)), {'en': ['weekly']})
        for amount in (-1, float('nan'), float('inf'), True):
            source['en']['plans'][0]['price'] = amount
            with self.assertRaises(ValueError):
                deploy.validate_plans(json.dumps(source))

    def test_upload_subscription_does_not_activate(self):
        p = self.write('plans.json', b'{"en":{"plans":[{"id":"weekly"}]}}')
        profile = dict(environment='test', ssh={}, hostingRoot=str(self.root),
                       subscriptionDirectory='subscription-configs/test',
                       subscriptionBaseUrl='https://example.invalid/subscription-configs/test')
        with patch.object(deploy, 'Remote') as remote, patch.object(deploy, 'fetch', return_value=p.read_bytes()):
            result = deploy.main(dict(action='uploadSubscription', profile=profile, localPath=str(p)))
        self.assertFalse(result['activated'])
        operations = [c.args[0] for c in remote.return_value.call.call_args_list]
        self.assertEqual(operations, ['upload'])

    def test_subscription_shell_override_keeps_other_exports(self):
        data = b'#!/bin/sh\nexport KEEP=unchanged\nexport WEB_SUBSCRIPTION_PLANS_URL="https://old.invalid/plans.json"\n'
        p = self.write('restart.sh', data)
        request = dict(operation='subscription', profile={
            'bridgeDropin': str(p), 'subscriptionOverrideType': 'shellExport'},
            expected=deploy.digest(data), url='https://new.invalid/plans.json',
            backup=str(self.root / 'backups/restart.sh'))
        with patch.object(deploy, 'run') as run, patch.object(deploy, 'restart'):
            deploy.worker(request)
        run.assert_not_called()
        self.assertIn(b'export KEEP=unchanged\n', p.read_bytes())
        self.assertIn(b'export WEB_SUBSCRIPTION_PLANS_URL=https://new.invalid/plans.json\n', p.read_bytes())

    def test_activation_updates_only_selected_environment(self):
        data = b'{"en":{"plans":[{"id":"weekly"}]}}'
        p = self.write('local.json', data)
        self.write('hosting/subscription-configs/production/selected.json', data)
        fixed = self.write('hosting/pet365_subscribe_prod.json', b'{"old":1}')
        other = self.write('hosting/pet365_subscribe.json', b'{"test":1}')
        override = self.write('override.conf', b'[Service]\nEnvironment="WEB_SUBSCRIPTION_PLANS_URL=https://old.invalid/old.json"\n')
        profile = dict(environment='production', ssh={}, hostingRoot=str(fixed.parent),
                       subscriptionDirectory='subscription-configs/production',
                       subscriptionBaseUrl='https://site.invalid/subscription-configs/production',
                       bridgeDropin=str(override), baseUrl='https://site.invalid',
                       backupRoot=str(self.root / 'backups'),
                       fixedFile=fixed.name, fixedUrls=['https://site.invalid/' + fixed.name])
        class LocalRemote:
            def __init__(self, config, password=None, sudo_password=None):
                pass
            def call(self, operation, **values):
                return deploy.worker(dict(operation=operation, **values))
        with patch.object(deploy, 'Remote', LocalRemote), patch.object(deploy, 'run'), \
                patch.object(deploy, 'restart'), patch.object(deploy, 'fetch', return_value=data):
            result = deploy.main(dict(action='activateSubscription', profile=profile, localPath=str(p),
                                     snapshot='selected.json', expected=deploy.digest(override.read_bytes())))
        self.assertEqual(result['status'], 'completed')
        self.assertEqual(fixed.read_bytes(), data)
        self.assertEqual(other.read_bytes(), b'{"test":1}')
        self.assertEqual(Path(result['fixedBackup']).read_bytes(), b'{"old":1}')
        self.assertIn(b'/subscription-configs/production/selected.json', override.read_bytes())


if __name__ == '__main__':
    unittest.main()

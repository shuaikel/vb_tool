part of '../main.dart';

class ConfiguratorIpaExtractService {
  Future<void> openAppleConfigurator() async {
    final result = await Process.run('open', ['-a', 'Apple Configurator']);
    if (result.exitCode != 0) {
      throw ProcessException(
        'open',
        const ['-a', 'Apple Configurator'],
        _processOutput(result),
        result.exitCode,
      );
    }
  }

  Future<List<ConfiguratorIpaExtraction>> scanAndCopy({
    required String cacheDirectory,
    required String outputDirectory,
    Set<String> seenSourcePaths = const {},
  }) async {
    final resolvedCacheDirectory = _expandHome(cacheDirectory.trim());
    final resolvedOutputDirectory = _expandHome(outputDirectory.trim());
    if (resolvedCacheDirectory.isEmpty) {
      throw const FormatException('缓存目录不能为空');
    }
    if (resolvedOutputDirectory.isEmpty) {
      throw const FormatException('输出目录不能为空');
    }

    final cache = Directory(resolvedCacheDirectory);
    if (!await cache.exists()) return const [];

    final output = Directory(resolvedOutputDirectory);
    await output.create(recursive: true);

    final ipaFiles = await _findIpaFiles(cache);
    final copied = <ConfiguratorIpaExtraction>[];
    for (final source in ipaFiles) {
      if (seenSourcePaths.contains(source.path)) continue;
      if (!await _waitUntilStable(source)) continue;

      final metadata = await _readMetadata(source);
      final fallback = _fileNameWithoutExtension(source.path);
      final outputName = configuratorIpaOutputFileName(
        metadata,
        fallback: fallback.isEmpty ? 'app' : fallback,
      );
      final destination = await _availableOutputFile(output, outputName);
      final copiedFile = await source.copy(destination.path);
      copied.add(
        ConfiguratorIpaExtraction(
          sourcePath: source.path,
          outputPath: copiedFile.path,
          bytes: await copiedFile.length(),
          metadata: metadata,
          copiedAt: DateTime.now(),
        ),
      );
    }

    return copied;
  }

  Future<List<File>> _findIpaFiles(Directory cache) async {
    final files = <File>[];
    await for (final entity in cache.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      if (!entity.path.toLowerCase().endsWith('.ipa')) continue;
      files.add(entity);
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  Future<bool> _waitUntilStable(File file) async {
    try {
      final first = await file.length();
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final second = await file.length();
      return first == second && second > 0;
    } on FileSystemException {
      return false;
    }
  }

  Future<ConfiguratorIpaMetadata> _readMetadata(File ipaFile) async {
    try {
      final bytes = await ipaFile.readAsBytes();
      final zip = archive.ZipDecoder().decodeBytes(bytes);
      archive.ArchiveFile? infoPlist;
      for (final file in zip.files) {
        final name = file.name;
        if (name.startsWith('Payload/') && name.endsWith('/Info.plist')) {
          infoPlist = file;
          break;
        }
      }
      if (infoPlist == null || !infoPlist.isFile) {
        return _emptyConfiguratorIpaMetadata;
      }

      final content = infoPlist.content;
      if (content is! List<int>) return _emptyConfiguratorIpaMetadata;
      return _parseInfoPlistBytes(Uint8List.fromList(content));
    } on Object {
      return _emptyConfiguratorIpaMetadata;
    }
  }

  Future<ConfiguratorIpaMetadata> _parseInfoPlistBytes(Uint8List bytes) async {
    final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
    if (text.startsWith('<?xml') || text.startsWith('<plist')) {
      return parseConfiguratorIpaInfoPlistXml(text);
    }

    final tempDir = await Directory.systemTemp.createTemp(
      'xwtool-configurator-plist-',
    );
    try {
      final plist = File('${tempDir.path}/Info.plist');
      await plist.writeAsBytes(bytes, flush: true);
      final result = await Process.run('/usr/bin/plutil', [
        '-convert',
        'json',
        '-o',
        '-',
        plist.path,
      ]);
      if (result.exitCode != 0) return _emptyConfiguratorIpaMetadata;
      final decoded = jsonDecode(result.stdout.toString());
      if (decoded is! Map) return _emptyConfiguratorIpaMetadata;
      return ConfiguratorIpaMetadata(
        displayName:
            _metadataString(decoded['CFBundleDisplayName']) ??
            _metadataString(decoded['CFBundleName']) ??
            '',
        bundleId: _metadataString(decoded['CFBundleIdentifier']) ?? '',
        version: _metadataString(decoded['CFBundleShortVersionString']) ?? '',
        build: _metadataString(decoded['CFBundleVersion']) ?? '',
      );
    } finally {
      await tempDir.delete(recursive: true).catchError((_) => tempDir);
    }
  }

  Future<File> _availableOutputFile(Directory output, String fileName) async {
    var candidate = File('${output.path}/$fileName');
    if (!await candidate.exists()) return candidate;

    final dot = fileName.toLowerCase().endsWith('.ipa')
        ? fileName.length - 4
        : fileName.length;
    final base = fileName.substring(0, dot);
    final extension = fileName.substring(dot);
    for (var index = 2; ; index++) {
      candidate = File('${output.path}/${base}_$index$extension');
      if (!await candidate.exists()) return candidate;
    }
  }

  String? _metadataString(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  String _fileNameWithoutExtension(String path) {
    final normalized = path.replaceAll('\\', '/');
    final fileName = normalized.split('/').last;
    if (fileName.toLowerCase().endsWith('.ipa')) {
      return fileName.substring(0, fileName.length - 4);
    }
    return fileName;
  }

  String _processOutput(ProcessResult result) {
    return [
      if (result.stdout.toString().trim().isNotEmpty)
        result.stdout.toString().trim(),
      if (result.stderr.toString().trim().isNotEmpty)
        result.stderr.toString().trim(),
    ].join('\n');
  }
}

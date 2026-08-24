import 'dart:convert';
import 'dart:io';

import 'package:api_mapping_cli/api_mapping_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('AtomicFileSetWriter', () {
    test('writes binary artifacts without UTF-8 conversion', () async {
      final project = await Directory.systemTemp.createTemp('binary_bundle_');
      addTearDown(() => project.delete(recursive: true));
      final bytes = <int>[0x50, 0x4b, 0x03, 0x04, 0xff, 0x00];

      await AtomicFileSetWriter().write(
        project.path,
        ArtifactBundle(
          const <String, String>{'generated/readme.txt': 'text\n'},
          binaryFiles: <String, List<int>>{'generated/output.xlsx': bytes},
        ),
      );

      expect(
        await File('${project.path}/generated/output.xlsx').readAsBytes(),
        bytes,
      );
    });

    test('rejects an output path shared by text and binary artifacts', () {
      expect(
        () => ArtifactBundle(
          const <String, String>{'generated/output.xlsx': 'text'},
          binaryFiles: <String, List<int>>{
            'generated/output.xlsx': <int>[0xff],
          },
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'output.path.write_conflict',
          ),
        ),
      );
    });

    test('creates parent directories and writes every bundled file', () async {
      final operations = _FakeFileSetOperations();
      final writer = AtomicFileSetWriter(operations: operations);

      await writer.write(
        '/project',
        ArtifactBundle(<String, String>{'lib/generated/model.dart': 'model'}),
      );

      expect(operations.textAt('/project/lib/generated/model.dart'), 'model');
      expect(operations.directories, contains('/project/lib/generated'));
    });

    test('does not replace a file when staging another file fails', () async {
      final operations = _FakeFileSetOperations(
        files: <String, List<int>>{
          '/project/a.txt': utf8.encode('old-a'),
          '/project/b.txt': utf8.encode('old-b'),
        },
        failWriteContaining: 'b.txt',
      );
      final writer = AtomicFileSetWriter(operations: operations);

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(<String, String>{'a.txt': 'new-a', 'b.txt': 'new-b'}),
        ),
        throwsStateError,
      );

      expect(operations.textAt('/project/a.txt'), 'old-a');
      expect(operations.textAt('/project/b.txt'), 'old-b');
      expect(operations.outputReplacementRenames, isZero);
    });

    test('restores all previous bytes when a replacement fails', () async {
      final operations = _FakeFileSetOperations(
        files: <String, List<int>>{
          '/project/a.txt': utf8.encode('old-a'),
          '/project/b.txt': utf8.encode('old-b'),
        },
        failOutputReplacementAt: 2,
      );
      final writer = AtomicFileSetWriter(operations: operations);

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(<String, String>{'a.txt': 'new-a', 'b.txt': 'new-b'}),
        ),
        throwsStateError,
      );

      expect(operations.textAt('/project/a.txt'), 'old-a');
      expect(operations.textAt('/project/b.txt'), 'old-b');
      expect(operations.temporaryDirectories, isEmpty);
    });

    test('deletes tracked outputs after all replacements succeed', () async {
      final operations = _FakeFileSetOperations(
        files: <String, List<int>>{
          '/project/lib/generated/old.dart': utf8.encode('old'),
        },
      );
      final writer = AtomicFileSetWriter(operations: operations);

      await writer.write(
        '/project',
        ArtifactBundle(
          <String, String>{'lib/generated/new.dart': 'new'},
          deletePaths: <String>{'lib/generated/old.dart'},
        ),
      );

      expect(operations.textAt('/project/lib/generated/old.dart'), isNull);
      expect(operations.textAt('/project/lib/generated/new.dart'), 'new');
    });

    test('restores tracked deletions when a replacement fails', () async {
      final operations = _FakeFileSetOperations(
        files: <String, List<int>>{
          '/project/lib/generated/old.dart': utf8.encode('old'),
          '/project/lib/generated/new.dart': utf8.encode('previous-new'),
        },
        failOutputReplacementAt: 1,
      );
      final writer = AtomicFileSetWriter(operations: operations);

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(
            <String, String>{'lib/generated/new.dart': 'new'},
            deletePaths: <String>{'lib/generated/old.dart'},
          ),
        ),
        throwsStateError,
      );

      expect(operations.textAt('/project/lib/generated/old.dart'), 'old');
      expect(
        operations.textAt('/project/lib/generated/new.dart'),
        'previous-new',
      );
      expect(operations.temporaryDirectories, isEmpty);
    });

    test('removes staging and backup directories after a successful write',
        () async {
      final operations = _FakeFileSetOperations();
      final writer = AtomicFileSetWriter(operations: operations);

      await writer.write(
        '/project',
        ArtifactBundle(<String, String>{'output.txt': 'new'}),
      );

      expect(operations.temporaryDirectories, isEmpty);
    });

    test('rejects a path that escapes the project root', () async {
      final writer = AtomicFileSetWriter(operations: _FakeFileSetOperations());

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(<String, String>{'../outside.txt': 'outside'}),
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'output.path.outside_project',
          ),
        ),
      );
    });

    test('rejects an absolute output path before staging files', () async {
      final operations = _FakeFileSetOperations();
      final writer = AtomicFileSetWriter(operations: operations);

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(<String, String>{'/outside.txt': 'outside'}),
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'output.path.outside_project',
          ),
        ),
      );
      expect(operations.directories, isEmpty);
    });

    test('rejects a destination parent that is a symlink outside the project',
        () async {
      final project = await Directory.systemTemp.createTemp('mapping_project_');
      final outside = await Directory.systemTemp.createTemp('mapping_outside_');
      addTearDown(() async {
        await project.delete(recursive: true);
        await outside.delete(recursive: true);
      });
      final escape = Link('${project.path}/escape');
      await escape.create(outside.path);
      final beforeProject = await _directoryEntries(project);
      final beforeOutside = await _directoryEntries(outside);

      await expectLater(
        AtomicFileSetWriter().write(
          project.path,
          ArtifactBundle(<String, String>{'escape/output.txt': 'outside'}),
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'output.path.outside_project',
          ),
        ),
      );

      expect(await _directoryEntries(project), beforeProject);
      expect(await _directoryEntries(outside), beforeOutside);
      expect(File('${outside.path}/output.txt').exists(), completion(isFalse));
    });

    test('rejects the project root itself as an output path', () async {
      final writer = AtomicFileSetWriter(operations: _FakeFileSetOperations());

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(<String, String>{'.': 'outside'}),
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'output.path.outside_project',
          ),
        ),
      );
    });

    test('rejects nested write and delete paths before staging', () async {
      final operations = _FakeFileSetOperations();
      final writer = AtomicFileSetWriter(operations: operations);

      await expectLater(
        writer.write(
          '/project',
          ArtifactBundle(
            <String, String>{'lib/old.dart/generated.dart': 'new'},
            deletePaths: <String>{'lib/old.dart'},
          ),
        ),
        throwsA(
          isA<ToolFailure>().having(
            (failure) => failure.code,
            'code',
            'output.path.nested_conflict',
          ),
        ),
      );
      expect(operations.directories, isEmpty);
    });
  });
}

Future<List<String>> _directoryEntries(Directory directory) async =>
    (await directory.list().toList())
        .map((entity) => p.basename(entity.path))
        .toList()
      ..sort();

final class _FakeFileSetOperations implements FileSetOperations {
  _FakeFileSetOperations({
    Map<String, List<int>> files = const <String, List<int>>{},
    this.failWriteContaining,
    this.failOutputReplacementAt,
  }) : _files = Map<String, List<int>>.from(files);

  final Map<String, List<int>> _files;
  final String? failWriteContaining;
  final int? failOutputReplacementAt;
  final Set<String> directories = <String>{};
  final List<String> deletedDirectories = <String>[];
  var outputReplacementRenames = 0;

  Set<String> get temporaryDirectories => directories
      .where(
        (directory) =>
            directory.contains('/.api_mapping_stage_') ||
            directory.contains('/.api_mapping_backup_'),
      )
      .toSet();

  String? textAt(String path) {
    final bytes = _files[p.normalize(path)];
    return bytes == null ? null : utf8.decode(bytes);
  }

  @override
  Future<void> createDirectory(String path) async {
    directories.add(p.normalize(path));
  }

  @override
  Future<void> deleteDirectory(String path) async {
    final normalized = p.normalize(path);
    deletedDirectories.add(normalized);
    directories.removeWhere(
      (directory) =>
          directory == normalized || p.isWithin(normalized, directory),
    );
    _files.removeWhere(
      (file, _) => file == normalized || p.isWithin(normalized, file),
    );
  }

  @override
  Future<void> deleteFile(String path) async {
    _files.remove(p.normalize(path));
  }

  @override
  Future<bool> fileExists(String path) async =>
      _files.containsKey(p.normalize(path));

  @override
  Future<List<int>> readFile(String path) async =>
      List<int>.from(_files[p.normalize(path)]!);

  @override
  Future<void> rename(String source, String destination) async {
    final normalizedSource = p.normalize(source);
    final normalizedDestination = p.normalize(destination);
    if (normalizedDestination.startsWith('/project/') &&
        !normalizedDestination.contains('/.api_mapping_')) {
      outputReplacementRenames += 1;
      if (outputReplacementRenames == failOutputReplacementAt) {
        throw StateError('configured replacement failure');
      }
    }
    final bytes = _files.remove(normalizedSource);
    if (bytes == null) {
      throw StateError('source does not exist: $normalizedSource');
    }
    _files[normalizedDestination] = bytes;
  }

  @override
  Future<void> writeFile(String path, List<int> bytes) async {
    final normalized = p.normalize(path);
    if (failWriteContaining != null &&
        normalized.contains(failWriteContaining!)) {
      throw StateError('configured staging failure');
    }
    _files[normalized] = List<int>.from(bytes);
  }
}

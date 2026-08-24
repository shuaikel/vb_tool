import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../errors/tool_failure.dart';
import 'file_set_operations.dart';
import 'project_output_path_validator.dart';

final class ArtifactBundle {
  ArtifactBundle(
    Map<String, String> textFiles, {
    Map<String, List<int>> binaryFiles = const <String, List<int>>{},
    Set<String> deletePaths = const <String>{},
  })  : textFiles = Map<String, String>.unmodifiable(textFiles),
        binaryFiles = Map<String, List<int>>.unmodifiable(
          binaryFiles.map(
            (path, bytes) => MapEntry<String, List<int>>(
              path,
              List<int>.unmodifiable(bytes),
            ),
          ),
        ),
        deletePaths = Set<String>.unmodifiable(deletePaths) {
    final conflicts =
        textFiles.keys.toSet().intersection(binaryFiles.keys.toSet());
    if (conflicts.isNotEmpty) {
      throw ToolFailure(
        code: 'output.path.write_conflict',
        message: 'An output path cannot be both text and binary.',
        details: <String, Object?>{'paths': conflicts.toList()..sort()},
      );
    }
  }

  final Map<String, String> textFiles;
  final Map<String, List<int>> binaryFiles;
  final Set<String> deletePaths;

  Map<String, List<int>> get files => Map<String, List<int>>.unmodifiable(
        <String, List<int>>{
          for (final entry in textFiles.entries)
            entry.key: List<int>.unmodifiable(utf8.encode(entry.value)),
          for (final entry in binaryFiles.entries) entry.key: entry.value,
        },
      );
}

abstract interface class ArtifactBundleWriter {
  Future<void> write(String projectRoot, ArtifactBundle bundle);
}

final class AtomicFileSetWriter implements ArtifactBundleWriter {
  AtomicFileSetWriter({
    FileSetOperations? operations,
    ProjectOutputPathValidator? pathValidator,
  })  : _operations = operations ?? const LocalFileSetOperations(),
        _pathValidator = pathValidator ?? const ProjectOutputPathValidator();

  final FileSetOperations _operations;
  final ProjectOutputPathValidator _pathValidator;

  @override
  Future<void> write(String projectRoot, ArtifactBundle bundle) async {
    final normalizedProjectRoot = p.normalize(projectRoot);
    final files = bundle.files;
    final paths = files.keys.toList()..sort();
    final deletePaths = bundle.deletePaths.toList()..sort();
    final conflicts = bundle.deletePaths.intersection(files.keys.toSet());
    if (conflicts.isNotEmpty) {
      throw ToolFailure(
        code: 'output.path.write_delete_conflict',
        message: 'An output path cannot be written and deleted together.',
        details: <String, Object?>{'paths': conflicts.toList()..sort()},
      );
    }
    final affectedPaths = <String>{...paths, ...deletePaths}.toList()..sort();
    final relativePaths = <String, String>{
      for (final path in affectedPaths)
        path: _pathValidator.validatedRelativePath(path),
    };
    _validateNoNestedPaths(relativePaths.values.toList()..sort());
    await _pathValidator.validateResolvedDestinations(
      normalizedProjectRoot,
      relativePaths.values,
    );
    final nonce =
        '${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 32)}';
    final stageRoot =
        p.join(normalizedProjectRoot, '.api_mapping_stage_$nonce');
    final backupRoot =
        p.join(normalizedProjectRoot, '.api_mapping_backup_$nonce');
    final replacements = <_Replacement>[];

    try {
      await _operations.createDirectory(stageRoot);
      await _operations.createDirectory(backupRoot);
      for (final path in paths) {
        final stagedPath = p.join(stageRoot, relativePaths[path]!);
        await _operations.createDirectory(p.dirname(stagedPath));
        await _operations.writeFile(stagedPath, files[path]!);
      }

      final replacementsByPath = <String, _Replacement>{};
      for (final path in affectedPaths) {
        final relativePath = relativePaths[path]!;
        final destination = p.join(normalizedProjectRoot, relativePath);
        final backup = p.join(backupRoot, relativePath);
        await _operations.createDirectory(p.dirname(destination));
        final replacement =
            _Replacement(destination: destination, backup: backup);
        replacements.add(replacement);
        replacementsByPath[path] = replacement;
        if (await _operations.fileExists(destination)) {
          await _operations.createDirectory(p.dirname(backup));
          await _operations.rename(destination, backup);
          replacement.backedUp = true;
        }
      }

      for (final path in paths) {
        final relativePath = relativePaths[path]!;
        final destination = p.join(normalizedProjectRoot, relativePath);
        await _operations.rename(p.join(stageRoot, relativePath), destination);
        replacementsByPath[path]!.replaced = true;
      }
    } catch (_) {
      await _restore(replacements);
      rethrow;
    } finally {
      await _deleteDirectoryIfPresent(stageRoot);
      await _deleteDirectoryIfPresent(backupRoot);
    }
  }

  void _validateNoNestedPaths(List<String> paths) {
    for (var outer = 0; outer < paths.length; outer++) {
      for (var inner = outer + 1; inner < paths.length; inner++) {
        if (!p.isWithin(paths[outer], paths[inner])) {
          continue;
        }
        throw ToolFailure(
          code: 'output.path.nested_conflict',
          message: 'Generated output paths cannot contain one another.',
          details: <String, Object?>{
            'paths': <String>[paths[outer], paths[inner]],
          },
        );
      }
    }
  }

  Future<void> _restore(List<_Replacement> replacements) async {
    for (final replacement in replacements.reversed) {
      if (replacement.replaced &&
          await _operations.fileExists(replacement.destination)) {
        await _operations.deleteFile(replacement.destination);
      }
      if (replacement.backedUp &&
          await _operations.fileExists(replacement.backup)) {
        await _operations.createDirectory(p.dirname(replacement.destination));
        await _operations.rename(replacement.backup, replacement.destination);
      }
    }
  }

  Future<void> _deleteDirectoryIfPresent(String path) async {
    try {
      await _operations.deleteDirectory(path);
    } on FileSystemException {
      // A staging directory can be absent if creating it failed.
    }
  }
}

final class _Replacement {
  _Replacement({required this.destination, required this.backup});

  final String destination;
  final String backup;
  var backedUp = false;
  var replaced = false;
}

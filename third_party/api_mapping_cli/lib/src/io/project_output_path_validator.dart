import 'dart:io';

import 'package:path/path.dart' as p;

import '../errors/tool_failure.dart';

final class ProjectOutputPathValidator {
  const ProjectOutputPathValidator();

  String validatedRelativePath(String path) {
    if (p.isAbsolute(path)) {
      throw _outsideProjectFailure(path);
    }
    final normalized = p.normalize(path);
    if (normalized == '.' ||
        normalized == '..' ||
        normalized.startsWith('../')) {
      throw _outsideProjectFailure(path);
    }
    return normalized;
  }

  Future<void> validateResolvedDestinations(
    String projectRoot,
    Iterable<String> relativePaths,
  ) async {
    final normalizedProjectRoot = p.normalize(projectRoot);
    final projectDirectory = Directory(normalizedProjectRoot);
    if (!await projectDirectory.exists()) {
      return;
    }
    final resolvedProjectRoot =
        p.normalize(await projectDirectory.resolveSymbolicLinks());
    for (final relativePath in relativePaths) {
      final validatedPath = validatedRelativePath(relativePath);
      final destination = p.join(normalizedProjectRoot, validatedPath);
      final resolvedParent = await _resolveExistingParent(destination);
      if (p.equals(resolvedProjectRoot, resolvedParent) ||
          p.isWithin(resolvedProjectRoot, resolvedParent)) {
        continue;
      }
      throw _outsideProjectFailure(relativePath);
    }
  }

  Future<String> _resolveExistingParent(String destination) async {
    var parent = p.dirname(destination);
    while (!await Directory(parent).exists()) {
      final nextParent = p.dirname(parent);
      if (nextParent == parent) {
        return p.normalize(parent);
      }
      parent = nextParent;
    }
    return p.normalize(await Directory(parent).resolveSymbolicLinks());
  }

  ToolFailure _outsideProjectFailure(String path) {
    return ToolFailure(
      code: 'output.path.outside_project',
      message: 'Generated output paths must stay inside the project root.',
      details: <String, Object?>{'path': path},
    );
  }
}

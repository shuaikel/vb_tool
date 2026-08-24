import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../errors/tool_failure.dart';
import 'sync_workflow.dart';

enum DifferenceKind { missing, changed, unexpected }

final class FileDifference {
  const FileDifference({
    required this.path,
    required this.kind,
  });

  final String path;
  final DifferenceKind kind;

  @override
  bool operator ==(Object other) =>
      other is FileDifference && other.path == path && other.kind == kind;

  @override
  int get hashCode => Object.hash(path, kind);
}

final class CheckRequest {
  const CheckRequest({
    required this.projectRoot,
    required this.contractDirectory,
  });

  final String projectRoot;
  final String contractDirectory;
}

final class CheckResult {
  CheckResult({required List<FileDifference> differences})
      : differences = List<FileDifference>.unmodifiable(differences);

  final List<FileDifference> differences;

  bool get isClean => differences.isEmpty;
}

final class CheckWorkflow {
  CheckWorkflow({SyncWorkflow? syncWorkflow})
      : _syncWorkflow = syncWorkflow ?? SyncWorkflow();

  final SyncWorkflow _syncWorkflow;

  Future<CheckResult> run(CheckRequest request) async {
    final projectRoot = p.normalize(request.projectRoot);
    await _validateConsumerPubspec(projectRoot);
    final result = await _syncWorkflow.build(
      SyncRequest(
        projectRoot: projectRoot,
        contractDirectory: request.contractDirectory,
      ),
    );
    final expectedFiles = result.bundle.files;
    final differences = <FileDifference>[];
    for (final path in expectedFiles.keys.toList()..sort()) {
      final file = File(p.join(projectRoot, path));
      if (!await file.exists()) {
        differences.add(
          FileDifference(path: path, kind: DifferenceKind.missing),
        );
        continue;
      }
      if (!_sameBytes(await file.readAsBytes(), expectedFiles[path]!)) {
        differences.add(
          FileDifference(path: path, kind: DifferenceKind.changed),
        );
      }
    }

    for (final path in result.bundle.deletePaths.toList()..sort()) {
      if (await File(p.join(projectRoot, path)).exists()) {
        differences.add(
          FileDifference(path: path, kind: DifferenceKind.unexpected),
        );
      }
    }
    differences.sort((left, right) => left.path.compareTo(right.path));
    return CheckResult(differences: differences);
  }

  Future<void> _validateConsumerPubspec(String projectRoot) async {
    final pubspec = File(p.join(projectRoot, 'pubspec.yaml'));
    if (!await pubspec.exists()) {
      return;
    }
    final document = loadYaml(await pubspec.readAsString());
    if (document is! YamlMap) {
      return;
    }
    final dependencies = document['dependencies'];
    if (dependencies is YamlMap &&
        dependencies.containsKey('api_mapping_cli')) {
      throw ToolFailure(
        code: 'check.consumer.runtime_dependency',
        message: 'api_mapping_cli must be a dev_dependency, not a dependency.',
        details: <String, Object?>{'path': pubspec.path},
      );
    }
    final flutter = document['flutter'];
    if (flutter is! YamlMap) {
      return;
    }
    final assets = flutter['assets'];
    if (assets is! YamlList) {
      return;
    }
    for (final asset in assets) {
      if (asset is String && _includesMappingArtifacts(asset)) {
        throw ToolFailure(
          code: 'check.consumer.asset.includes_mapping_tool',
          message: 'Flutter assets must not include tool/api_mapping.',
          details: <String, Object?>{'path': pubspec.path, 'asset': asset},
        );
      }
    }
  }

  bool _includesMappingArtifacts(String asset) {
    final normalizedAsset = p.normalize(asset);
    const mappingDirectory = 'tool/api_mapping';
    return normalizedAsset == '.' ||
        p.equals(normalizedAsset, mappingDirectory) ||
        p.isWithin(normalizedAsset, mappingDirectory) ||
        p.isWithin(mappingDirectory, normalizedAsset);
  }

  bool _sameBytes(List<int> left, List<int> right) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index += 1) {
      if (left[index] != right[index]) {
        return false;
      }
    }
    return true;
  }
}

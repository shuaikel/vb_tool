import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;

import '../config/app_config_codec.dart';
import '../config/mapping_lock_codec.dart';
import '../config/tracking_lock_codec.dart';
import '../errors/tool_failure.dart';
import '../io/atomic_file_set_writer.dart';
import '../io/project_output_path_validator.dart';
import '../model/app_config.dart';
import '../workflow/check_workflow.dart';
import '../workflow/init_workflow.dart';
import '../workflow/sync_workflow.dart';

typedef InitPlan = InitArtifacts Function(InitRequest request);
typedef SyncCommand = Future<SyncResult> Function(SyncRequest request);
typedef CheckCommand = Future<CheckResult> Function(CheckRequest request);
typedef ContractDirectoryResolver = Future<String> Function();
typedef DefaultTemplatePathResolver = Future<String> Function();
typedef DefaultSensorTemplatePathResolver = Future<String> Function();
typedef DefaultBackendTrackTemplatePathResolver = Future<String> Function();

final class CliRunner {
  CliRunner({
    String? projectRoot,
    StringSink? stdout,
    StringSink? stderr,
    InitPlan? initPlan,
    SyncCommand? sync,
    CheckCommand? check,
    ArtifactBundleWriter? writer,
    ContractDirectoryResolver? bundledContractDirectory,
    DefaultTemplatePathResolver? defaultTemplatePath,
    DefaultSensorTemplatePathResolver? defaultSensorTemplatePath,
    DefaultBackendTrackTemplatePathResolver? defaultBackendTrackTemplatePath,
  })  : _projectRoot = projectRoot,
        _stdout = stdout ?? ioStdout,
        _stderr = stderr ?? ioStderr,
        _initPlan = initPlan ?? const InitWorkflow().plan,
        _sync = sync ?? SyncWorkflow().sync,
        _check = check ?? CheckWorkflow().run,
        _writer = writer ?? AtomicFileSetWriter(),
        _bundledContractDirectory =
            bundledContractDirectory ?? _resolveBundledContractDirectory,
        _defaultTemplatePath =
            defaultTemplatePath ?? _resolveBundledDefaultTemplatePath,
        _defaultSensorTemplatePath =
            defaultSensorTemplatePath ?? _resolveBundledSensorTemplatePath,
        _defaultBackendTrackTemplatePath = defaultBackendTrackTemplatePath ??
            _resolveBundledBackendTrackTemplatePath;

  final String? _projectRoot;
  final StringSink _stdout;
  final StringSink _stderr;
  final InitPlan _initPlan;
  final SyncCommand _sync;
  final CheckCommand _check;
  final ArtifactBundleWriter _writer;
  final ContractDirectoryResolver _bundledContractDirectory;
  final DefaultTemplatePathResolver _defaultTemplatePath;
  final DefaultSensorTemplatePathResolver _defaultSensorTemplatePath;
  final DefaultBackendTrackTemplatePathResolver
      _defaultBackendTrackTemplatePath;

  Future<int> run(List<String> arguments) async {
    if (arguments.isEmpty ||
        arguments.first == '--help' ||
        arguments.first == '-h') {
      _writeUsage(_stderr);
      return arguments.isEmpty ? 64 : 0;
    }

    final command = arguments.first;
    final parser = _parserFor(command);
    if (parser == null) {
      _stderr.writeln('Unknown command: $command');
      _writeUsage(_stderr);
      return 64;
    }

    late ArgResults options;
    try {
      options = parser.parse(arguments.skip(1));
    } on FormatException catch (error) {
      _stderr.writeln(error.message);
      _writeUsage(_stderr);
      return 64;
    }
    if (options['help'] as bool) {
      _writeUsage(_stdout);
      return 0;
    }

    try {
      return switch (command) {
        'init' => await _runInit(options),
        'sync' => await _runSync(options),
        'check' => await _runCheck(options),
        _ => 64,
      };
    } on _UsageFailure catch (failure) {
      _stderr.writeln(failure.message);
      _writeUsage(_stderr);
      return 64;
    } on ToolFailure catch (failure) {
      _stderr.writeln(failure.toString());
      return 2;
    } on FileSystemException catch (error) {
      _stderr.writeln(error.message);
      return 2;
    } catch (error, stackTrace) {
      _stderr.writeln('Unexpected internal error: $error');
      if (options['verbose'] as bool) {
        _stderr.writeln(stackTrace);
      }
      return 70;
    }
  }

  ArgParser? _parserFor(String command) {
    final parser = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addFlag('verbose', negatable: false)
      ..addOption('project');
    switch (command) {
      case 'init':
        parser
          ..addOption('app')
          ..addOption('app-key')
          ..addOption('version')
          ..addOption('template')
          ..addOption('seed')
          ..addOption('dart-output')
          ..addOption('class-prefix')
          ..addOption('class-suffix')
          ..addOption('mapped-name-member')
          ..addOption('sensor-template')
          ..addOption('backend-track-template');
        return parser;
      case 'sync':
      case 'check':
        parser.addOption('contracts');
        return parser;
      default:
        return null;
    }
  }

  Future<int> _runInit(ArgResults options) async {
    final app = _requiredOption(options, 'app');
    final version = _requiredOption(options, 'version');
    final generation = DartGenerationConfig(
      dartOutput: _requiredOption(options, 'dart-output'),
      classPrefix: _requiredOption(options, 'class-prefix'),
      classSuffix: _requiredOption(options, 'class-suffix'),
      mappedNameMember: _requiredOption(options, 'mapped-name-member'),
    );
    final sensorMapping = SensorMappingConfig(
      localNamePrefix: 's_',
      dartOutput: 'lib/api_mapping/generated/sensor_mapping.g.dart',
      eventClassName: '${generation.classPrefix}SensorEvents',
      eventPropertyClassName: '${generation.classPrefix}SensorEventProperties',
      userPropertyClassName: '${generation.classPrefix}SensorUserProperties',
    );
    final backendTrackMapping = BackendTrackMappingConfig(
      localNamePrefix: 't_',
      dartOutput: 'lib/api_mapping/generated/backend_track_mapping.g.dart',
      eventClassName: '${generation.classPrefix}BackendTrackEvents',
    );
    final projectRoot = _projectRootFor(options);
    final configPath =
        p.join(projectRoot, 'tool/api_mapping/app_contract.yaml');
    if (await File(configPath).exists()) {
      _stdout.writeln(
        'An API mapping configuration already exists: $configPath',
      );
      _stdout.writeln('Skipped init. Run sync or check for existing projects.');
      return 0;
    }
    await const ProjectOutputPathValidator().validateResolvedDestinations(
      projectRoot,
      <String>[
        generation.dartOutput,
        sensorMapping.dartOutput,
        backendTrackMapping.dartOutput,
      ],
    );
    final template = options['template'] as String?;
    final templatePath = template == null || template.trim().isEmpty
        ? await _defaultTemplatePath()
        : _resolveProjectPath(projectRoot, template);
    final templateText = await File(templatePath).readAsString();
    final sensorTemplatePath = await _templatePath(
      projectRoot: projectRoot,
      optionValue: options['sensor-template'] as String?,
      defaultResolver: _defaultSensorTemplatePath,
    );
    final backendTrackTemplatePath = await _templatePath(
      projectRoot: projectRoot,
      optionValue: options['backend-track-template'] as String?,
      defaultResolver: _defaultBackendTrackTemplatePath,
    );
    final sensorTemplateBytes = await File(sensorTemplatePath).readAsBytes();
    final backendTrackTemplateBytes =
        await File(backendTrackTemplatePath).readAsBytes();
    final artifacts = _initPlan(
      InitRequest(
        app: app,
        appVersion: version,
        appKey: (options['app-key'] as String?) ?? '',
        namingSeed: (options['seed'] as String?) ?? _newNamingSeed(),
        templatePath: 'tool/api_mapping/parameter_template.csv',
        templateText: templateText,
        generation: generation,
        sensorTemplateBytes: sensorTemplateBytes,
        backendTrackTemplateBytes: backendTrackTemplateBytes,
        sensorMapping: sensorMapping,
        backendTrackMapping: backendTrackMapping,
      ),
    );
    await _writer.write(
      projectRoot,
      ArtifactBundle(<String, String>{
        'tool/api_mapping/app_contract.yaml':
            const AppConfigCodec().encode(artifacts.config),
        'tool/api_mapping/parameter_alias.lock.yaml':
            const MappingLockCodec().encode(artifacts.lock),
        'tool/api_mapping/sensor_mapping.lock.yaml':
            const SensorMappingLockCodec().encode(artifacts.sensorLock),
        'tool/api_mapping/backend_track_mapping.lock.yaml':
            const BackendTrackMappingLockCodec()
                .encode(artifacts.backendTrackLock),
        'tool/api_mapping/parameter_template.csv': templateText,
        'tool/api_mapping/init_report.md': artifacts.reportMarkdown,
      }, binaryFiles: <String, List<int>>{
        'tool/api_mapping/sensor_mapping_template.xlsx': sensorTemplateBytes,
        'tool/api_mapping/backend_track_mapping_template.xlsx':
            backendTrackTemplateBytes,
      }),
    );
    _stdout.writeln('Initialized API mapping configuration.');
    return 0;
  }

  Future<int> _runSync(ArgResults options) async {
    final request = await _syncRequest(options);
    await _sync(request);
    _stdout.writeln('API mapping synchronized.');
    return 0;
  }

  Future<int> _runCheck(ArgResults options) async {
    final request = await _syncRequest(options);
    final result = await _check(
      CheckRequest(
        projectRoot: request.projectRoot,
        contractDirectory: request.contractDirectory,
      ),
    );
    if (result.isClean) {
      _stdout.writeln('API mapping is synchronized.');
      return 0;
    }
    _stdout.writeln('API mapping drift detected:');
    for (final difference in result.differences) {
      _stdout.writeln('${difference.kind.name}: ${difference.path}');
    }
    return 2;
  }

  Future<SyncRequest> _syncRequest(ArgResults options) async {
    final projectRoot = _projectRootFor(options);
    final contracts = options['contracts'] as String?;
    return SyncRequest(
      projectRoot: projectRoot,
      contractDirectory: contracts == null
          ? await _bundledContractDirectory()
          : _resolveProjectPath(Directory.current.path, contracts),
    );
  }

  String _projectRootFor(ArgResults options) {
    return p.normalize(
      _projectRoot ??
          _resolveProjectPath(
              Directory.current.path, options['project'] as String?),
    );
  }

  String _resolveProjectPath(String projectRoot, String? path) {
    if (path == null || path.isEmpty) {
      return projectRoot;
    }
    return p.isAbsolute(path) ? p.normalize(path) : p.join(projectRoot, path);
  }

  Future<String> _templatePath({
    required String projectRoot,
    required String? optionValue,
    required Future<String> Function() defaultResolver,
  }) async {
    if (optionValue == null || optionValue.trim().isEmpty) {
      return defaultResolver();
    }
    return _resolveProjectPath(projectRoot, optionValue);
  }

  String _requiredOption(ArgResults options, String name) {
    final value = options[name] as String?;
    if (value == null || value.trim().isEmpty) {
      throw _UsageFailure('Missing required option: --$name');
    }
    return value;
  }

  String _newNamingSeed() {
    final random = Random.secure();
    return base64UrlEncode(
      List<int>.generate(18, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
  }

  void _writeUsage(StringSink sink) {
    sink.writeln('Usage: api-mapping <init|sync|check> [options]');
    sink.writeln(
      '  init --app <name> --version <version> '
      '--dart-output <path> --class-prefix <name> '
      '--class-suffix <name> --mapped-name-member <name> '
      '[--template <csv>]',
    );
    sink.writeln('  sync [--project <path>] [--contracts <path>]');
    sink.writeln('  check [--project <path>] [--contracts <path>]');
  }

  static Future<String> _resolveBundledContractDirectory() async {
    final libraryUri = await Isolate.resolvePackageUri(
      Uri.parse('package:api_mapping_cli/api_mapping_cli.dart'),
    );
    if (libraryUri == null || libraryUri.scheme != 'file') {
      throw StateError('Unable to resolve bundled API mapping contracts.');
    }
    return p.normalize(
      p.join(
          File.fromUri(libraryUri).parent.parent.path, 'contracts/endpoints'),
    );
  }

  static Future<String> _resolveBundledDefaultTemplatePath() async {
    final libraryUri = await Isolate.resolvePackageUri(
      Uri.parse('package:api_mapping_cli/api_mapping_cli.dart'),
    );
    if (libraryUri == null || libraryUri.scheme != 'file') {
      throw StateError('Unable to resolve the bundled legacy mapping CSV.');
    }
    return p.normalize(
      p.join(File.fromUri(libraryUri).parent.parent.path, 'legacy_mapping.csv'),
    );
  }

  static Future<String> _resolveBundledSensorTemplatePath() =>
      _resolveBundledPackageFile('sensor_mapping.xlsx');

  static Future<String> _resolveBundledBackendTrackTemplatePath() =>
      _resolveBundledPackageFile('backend_track_mapping.xlsx');

  static Future<String> _resolveBundledPackageFile(String fileName) async {
    final libraryUri = await Isolate.resolvePackageUri(
      Uri.parse('package:api_mapping_cli/api_mapping_cli.dart'),
    );
    if (libraryUri == null || libraryUri.scheme != 'file') {
      throw StateError(
          'Unable to resolve bundled mapping template: $fileName.');
    }
    return p.normalize(
        p.join(File.fromUri(libraryUri).parent.parent.path, fileName));
  }
}

final class _UsageFailure implements Exception {
  const _UsageFailure(this.message);

  final String message;
}

final StringSink ioStdout = stdout;
final StringSink ioStderr = stderr;

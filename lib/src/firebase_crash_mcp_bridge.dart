part of '../main.dart';

class FirebaseCrashMcpBridge {
  FirebaseCrashMcpBridge(this.dataSource);

  final FirebaseCrashDataSource dataSource;
  HttpServer? _server;

  bool get isRunning => _server != null;

  String? get url {
    final port = _server?.port;
    if (port == null) return null;
    return 'http://127.0.0.1:$port/mcp';
  }

  Future<FirebaseCrashMcpBridgeStatus> start({int port = 0}) async {
    if (_server != null) {
      return FirebaseCrashMcpBridgeStatus(port: _server!.port, url: url!);
    }

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _server = server;
    unawaited(_serve(server));
    return FirebaseCrashMcpBridgeStatus(port: server.port, url: url!);
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  Future<void> _serve(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handleHttpRequest(request));
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    try {
      _applyCorsHeaders(request.response);
      if (request.method == 'OPTIONS') {
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
        return;
      }

      if (request.uri.path != '/mcp' || request.method != 'POST') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final origin = request.headers.value('origin');
      if (origin != null &&
          origin.isNotEmpty &&
          !origin.startsWith('http://127.0.0.1') &&
          !origin.startsWith('http://localhost')) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.write('forbidden origin');
        await request.response.close();
        return;
      }

      final body = await utf8.decoder.bind(request).join();
      final decoded = jsonDecode(body);
      if (decoded is List) {
        final responses = <Object?>[];
        for (final item in decoded) {
          if (item is Map) {
            responses.add(await handleJsonRpc(_jsonObjectMap(item)));
          }
        }
        _writeJson(request.response, responses);
      } else if (decoded is Map) {
        _writeJson(
          request.response,
          await handleJsonRpc(_jsonObjectMap(decoded)),
        );
      } else {
        _writeJson(
          request.response,
          _jsonRpcError(null, -32600, 'Invalid Request'),
        );
      }
    } on Object catch (error) {
      _writeJson(
        request.response,
        _jsonRpcError(null, -32603, error.toString()),
      );
    }
  }

  Future<Map<String, Object?>> handleJsonRpc(
    Map<String, Object?> request,
  ) async {
    final id = request['id'];
    final method = request['method']?.toString() ?? '';
    if (method == 'initialize') {
      return _jsonRpcResult(id, {
        'protocolVersion': '2026-07-28',
        'serverInfo': {'name': 'xwtool-firebase-crash', 'version': '0.1.0'},
        'capabilities': {
          'tools': {'listChanged': false},
        },
      });
    }
    if (method == 'server/discover') {
      return _jsonRpcResult(id, {
        'name': 'xwtool-firebase-crash',
        'url': url,
        'tools': firebaseCrashMcpTools(),
      });
    }
    if (method == 'notifications/initialized') {
      return _jsonRpcResult(id, <String, Object?>{});
    }
    if (method == 'tools/list') {
      return _jsonRpcResult(id, {'tools': firebaseCrashMcpTools()});
    }
    if (method == 'tools/call') {
      return _jsonRpcResult(
        id,
        await _callTool(
          _jsonObjectMap(
            request['params'] is Map ? request['params'] as Map : const {},
          ),
        ),
      );
    }
    return _jsonRpcError(id, -32601, 'Method not found: $method');
  }

  Future<Map<String, Object?>> _callTool(Map<String, Object?> params) async {
    final name = params['name']?.toString() ?? '';
    final arguments = _jsonObjectMap(
      params['arguments'] is Map ? params['arguments'] as Map : const {},
    );

    try {
      final structured = await _structuredToolCall(name, arguments);
      return {
        'content': [
          {
            'type': 'text',
            'text': const JsonEncoder.withIndent('  ').convert(structured),
          },
        ],
        'structuredContent': structured,
      };
    } on Object catch (error) {
      return {
        'isError': true,
        'content': [
          {'type': 'text', 'text': error.toString()},
        ],
      };
    }
  }

  Future<Map<String, Object?>> _structuredToolCall(
    String name,
    Map<String, Object?> arguments,
  ) async {
    switch (name) {
      case 'firebase_crash_list_reports':
        final result = await dataSource.listReports(
          projectId: arguments['projectId']?.toString() ?? '',
          appId: arguments['appId']?.toString() ?? '',
          pageSize: _positiveInt(arguments['pageSize'], fallback: 25),
          pageToken: arguments['pageToken']?.toString() ?? '',
        );
        return {
          'reports': result.items.map((report) => report.raw).toList(),
          'nextPageToken': result.nextPageToken,
          'raw': result.raw,
        };
      case 'firebase_crash_list_records':
        final result = await dataSource.listCrashRecords(
          projectId: arguments['projectId']?.toString() ?? '',
          appId: arguments['appId']?.toString() ?? '',
          pageSize: _positiveInt(arguments['pageSize'], fallback: 25),
          forceRefresh: _boolArgument(arguments['forceRefresh']),
        );
        return {
          'crashRecords': result.items
              .map((record) => record.toJson())
              .toList(),
          'raw': result.raw,
        };
      case 'firebase_crash_get_report':
        return {
          'report': await dataSource.getReport(
            reportName: arguments['reportName']?.toString() ?? '',
            pageSize: _positiveInt(arguments['pageSize'], fallback: 25),
            filterJson: arguments['filterJson']?.toString() ?? '',
            pageToken: arguments['pageToken']?.toString() ?? '',
          ),
        };
      case 'firebase_crash_get_issue':
        final issue = await dataSource.getIssue(
          issueName: arguments['issueName']?.toString() ?? '',
        );
        return {'issue': issue.raw};
      case 'firebase_crash_list_events':
        final result = await dataSource.listEvents(
          projectId: arguments['projectId']?.toString() ?? '',
          appId: arguments['appId']?.toString() ?? '',
          issueId: arguments['issueId']?.toString() ?? '',
          filterJson: arguments['filterJson']?.toString() ?? '',
          pageSize: _positiveInt(arguments['pageSize'], fallback: 10),
          pageToken: arguments['pageToken']?.toString() ?? '',
        );
        return {
          'events': result.items.map((event) => event.raw).toList(),
          'nextPageToken': result.nextPageToken,
          'raw': result.raw,
        };
      case 'firebase_crash_build_bugfix_context':
        final text = await dataSource.buildBugfixContext(
          projectId: arguments['projectId']?.toString() ?? '',
          appId: arguments['appId']?.toString() ?? '',
          issueName: arguments['issueName']?.toString() ?? '',
          issueId: arguments['issueId']?.toString() ?? '',
          repositoryPath: arguments['repositoryPath']?.toString() ?? '',
          eventPageSize: _positiveInt(arguments['eventPageSize'], fallback: 10),
        );
        return {'contextText': text};
      default:
        throw FormatException('未知 MCP 工具: $name');
    }
  }

  int _positiveInt(Object? value, {required int fallback}) {
    final parsed = _jsonInt(value);
    if (parsed <= 0) return fallback;
    return parsed;
  }

  bool _boolArgument(Object? value) {
    if (value is bool) return value;
    return value?.toString().toLowerCase() == 'true';
  }
}

List<Map<String, Object?>> firebaseCrashMcpTools() {
  return [
    _firebaseCrashMcpTool(
      name: 'firebase_crash_list_reports',
      description: 'List Crashlytics reports for a Firebase app.',
      properties: {
        'projectId': _stringSchema('Firebase project id.'),
        'appId': _stringSchema('Firebase app id, for example 1:...:ios:...'),
      },
      required: const ['projectId', 'appId'],
    ),
    _firebaseCrashMcpTool(
      name: 'firebase_crash_get_report',
      description: 'Get one Crashlytics report by full resource name.',
      properties: {
        'reportName': _stringSchema('projects/*/apps/*/reports/*'),
        'pageSize': _integerSchema('Max nested items to return.'),
        'filterJson': _stringSchema('Optional ReportFilter JSON string.'),
        'pageToken': _stringSchema('Optional pagination token.'),
      },
      required: const ['reportName'],
    ),
    _firebaseCrashMcpTool(
      name: 'firebase_crash_list_records',
      description:
          'List Crashlytics issue records by scanning available reports.',
      properties: {
        'projectId': _stringSchema('Firebase project id.'),
        'appId': _stringSchema('Firebase app id.'),
        'pageSize': _integerSchema('Max crash records to return.'),
        'forceRefresh': _booleanSchema(
          'When true, bypass the 5-minute XWTool cache and request Firebase.',
        ),
      },
      required: const ['projectId', 'appId'],
    ),
    _firebaseCrashMcpTool(
      name: 'firebase_crash_get_issue',
      description: 'Get one Crashlytics issue by full resource name.',
      properties: {'issueName': _stringSchema('projects/*/apps/*/issues/*')},
      required: const ['issueName'],
    ),
    _firebaseCrashMcpTool(
      name: 'firebase_crash_list_events',
      description: 'List Crashlytics events, optionally filtered by issue id.',
      properties: {
        'projectId': _stringSchema('Firebase project id.'),
        'appId': _stringSchema('Firebase app id.'),
        'issueId': _stringSchema('Optional Crashlytics issue id.'),
        'filterJson': _stringSchema('Optional EventFilter JSON string.'),
        'pageSize': _integerSchema('Max events to return.'),
        'pageToken': _stringSchema('Optional pagination token.'),
      },
      required: const ['projectId', 'appId'],
    ),
    _firebaseCrashMcpTool(
      name: 'firebase_crash_build_bugfix_context',
      description: 'Build a compact crash context for an agent fixing code.',
      properties: {
        'projectId': _stringSchema('Firebase project id.'),
        'appId': _stringSchema('Firebase app id.'),
        'issueName': _stringSchema('Optional projects/*/apps/*/issues/* name.'),
        'issueId': _stringSchema('Optional Crashlytics issue id.'),
        'repositoryPath': _stringSchema(
          'Optional local source repository path.',
        ),
        'eventPageSize': _integerSchema('Max events to include.'),
      },
      required: const ['projectId', 'appId'],
    ),
  ];
}

Map<String, Object?> _firebaseCrashMcpTool({
  required String name,
  required String description,
  required Map<String, Object?> properties,
  required List<String> required,
}) {
  return {
    'name': name,
    'description': description,
    'inputSchema': {
      'type': 'object',
      'properties': properties,
      'required': required,
    },
  };
}

Map<String, Object?> _stringSchema(String description) {
  return {'type': 'string', 'description': description};
}

Map<String, Object?> _integerSchema(String description) {
  return {'type': 'integer', 'description': description, 'minimum': 1};
}

Map<String, Object?> _booleanSchema(String description) {
  return {'type': 'boolean', 'description': description};
}

Map<String, Object?> _jsonRpcResult(Object? id, Object? result) {
  return {'jsonrpc': '2.0', 'id': id, 'result': result};
}

Map<String, Object?> _jsonRpcError(Object? id, int code, String message) {
  return {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };
}

void _applyCorsHeaders(HttpResponse response) {
  response.headers
    ..set(HttpHeaders.accessControlAllowOriginHeader, 'http://127.0.0.1')
    ..set(HttpHeaders.accessControlAllowMethodsHeader, 'POST, OPTIONS')
    ..set(
      HttpHeaders.accessControlAllowHeadersHeader,
      'content-type, mcp-protocol-version, mcp-session-id',
    );
}

void _writeJson(HttpResponse response, Object? body) {
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(body));
  unawaited(response.close());
}

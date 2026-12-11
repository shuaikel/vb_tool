part of '../main.dart';

abstract class FirebaseCrashDataSource {
  Future<FirebaseCrashQueryResult<FirebaseCrashReport>> listReports({
    required String projectId,
    required String appId,
    int pageSize,
    String pageToken,
  });

  Future<FirebaseCrashQueryResult<FirebaseCrashRecord>> listCrashRecords({
    required String projectId,
    required String appId,
    int pageSize,
    bool forceRefresh,
  });

  Future<Map<String, Object?>> getReport({
    required String reportName,
    int pageSize,
    String filterJson,
    String pageToken,
  });

  Future<FirebaseCrashIssue> getIssue({required String issueName});

  Future<FirebaseCrashQueryResult<FirebaseCrashEvent>> listEvents({
    required String projectId,
    required String appId,
    String issueId,
    String filterJson,
    int pageSize,
    String pageToken,
  });

  Future<String> buildBugfixContext({
    required String projectId,
    required String appId,
    String issueName,
    String issueId,
    String repositoryPath,
    int eventPageSize,
  });
}

class FirebaseCrashService implements FirebaseCrashDataSource {
  FirebaseCrashService({HttpClient? client}) : _client = client ?? HttpClient();

  static const _scope = 'https://www.googleapis.com/auth/cloud-platform';

  final HttpClient _client;
  FirebaseServiceAccountCredential? _credential;
  FirebaseAccessToken? _accessToken;

  bool get hasCredential => _credential != null;

  FirebaseServiceAccountCredential? get credential => _credential;

  Future<FirebaseServiceAccountCredential?> loadCachedCredential() async {
    final file = File(_cachedServiceAccountPath());
    if (!await file.exists()) return null;
    final credential = parseFirebaseServiceAccountJson(
      await file.readAsString(),
    );
    _credential = credential;
    return credential;
  }

  Future<FirebaseServiceAccountCredential> importCredentialFile(
    String sourcePath,
  ) async {
    final source = File(_expandHome(sourcePath.trim()));
    if (!await source.exists()) {
      throw FileSystemException('SA JSON 文件不存在', source.path);
    }
    final content = await source.readAsString();
    final credential = parseFirebaseServiceAccountJson(content);
    final target = File(_cachedServiceAccountPath());
    await target.parent.create(recursive: true);
    await target.writeAsString(content, flush: true);
    _credential = credential;
    _accessToken = null;
    return credential;
  }

  Future<FirebaseCrashQueryResult<FirebaseAppOption>> listIosApps({
    required String projectId,
    int pageSize = 100,
    String pageToken = '',
  }) async {
    final uri = buildFirebaseIosAppsListUri(
      projectId: projectId,
      pageSize: pageSize,
      pageToken: pageToken,
    );
    final data = await _authorizedGet(uri);
    final apps = [
      for (final item in (data['apps'] as List? ?? const []))
        if (item is Map) FirebaseAppOption.fromJson(item),
    ];
    return FirebaseCrashQueryResult<FirebaseAppOption>(
      items: apps,
      raw: data,
      nextPageToken: data['nextPageToken']?.toString() ?? '',
    );
  }

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashReport>> listReports({
    required String projectId,
    required String appId,
    int pageSize = 25,
    String pageToken = '',
  }) async {
    final uri = buildFirebaseCrashReportsListUri(
      projectId: projectId,
      appId: appId,
    );
    final data = await _authorizedGet(uri);
    final reports = [
      for (final item in (data['reports'] as List? ?? const []))
        if (item is Map) FirebaseCrashReport.fromJson(item),
    ];
    return FirebaseCrashQueryResult<FirebaseCrashReport>(
      items: reports,
      raw: data,
      nextPageToken: data['nextPageToken']?.toString() ?? '',
    );
  }

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashRecord>> listCrashRecords({
    required String projectId,
    required String appId,
    int pageSize = 25,
    bool forceRefresh = false,
  }) async {
    final normalizedProjectId = projectId.trim();
    final normalizedAppId = appId.trim();
    if (!forceRefresh) {
      final cached = await readCrashRecordsCache(
        projectId: normalizedProjectId,
        appId: normalizedAppId,
      );
      if (cached != null) {
        return FirebaseCrashQueryResult<FirebaseCrashRecord>(
          items: cached.records.take(pageSize).toList(),
          raw: {
            'cache': {
              'hit': true,
              'cachedAt': cached.cachedAt.toIso8601String(),
              'ttlSeconds': 300,
            },
            ...cached.raw,
          },
        );
      }
    }

    final reportsResult = await listReports(projectId: projectId, appId: appId);
    final reports =
        reportsResult.items
            .where(shouldScanFirebaseCrashReportForRecords)
            .toList()
          ..sort(_compareCrashReportPriority);
    final records = <FirebaseCrashRecord>[];
    final scannedReportNames = <String>[];
    final scannedReportErrors = <Map<String, Object?>>[];
    final rawReports = <Map<String, Object?>>[];

    for (final report in reports.take(8)) {
      if (records.length >= pageSize) break;
      try {
        final reportData = await getReport(
          reportName: report.name,
          pageSize: pageSize,
        );
        scannedReportNames.add(report.name);
        rawReports.add(reportData);
        records.addAll(parseFirebaseCrashRecordsFromReport(reportData));
      } on Object catch (error) {
        scannedReportErrors.add({
          'reportName': report.name,
          'error': error.toString(),
        });
      }
    }

    final result = FirebaseCrashQueryResult<FirebaseCrashRecord>(
      items: records.take(pageSize).toList(),
      raw: {
        'cache': {'hit': false},
        'availableReports': reportsResult.raw,
        'scannedReportNames': scannedReportNames,
        'skippedReportNames': reportsResult.items
            .where((report) => !shouldScanFirebaseCrashReportForRecords(report))
            .map((report) => report.name)
            .toList(),
        'scannedReportErrors': scannedReportErrors,
        'scannedReports': rawReports,
      },
    );
    await writeCrashRecordsCache(
      FirebaseCrashRecordCache(
        projectId: normalizedProjectId,
        appId: normalizedAppId,
        cachedAt: DateTime.now(),
        records: result.items,
        raw: result.raw,
      ),
    );
    return result;
  }

  Future<FirebaseCrashRecordCache?> readCrashRecordsCache({
    required String projectId,
    required String appId,
  }) async {
    final file = File(
      _cachedCrashRecordsPath(projectId: projectId, appId: appId),
    );
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) return null;
    final cache = FirebaseCrashRecordCache.fromJson(decoded);
    if (!cache.isFresh(
      projectId: projectId,
      appId: appId,
      now: DateTime.now(),
    )) {
      return null;
    }
    return cache;
  }

  Future<void> writeCrashRecordsCache(FirebaseCrashRecordCache cache) async {
    final file = File(
      _cachedCrashRecordsPath(projectId: cache.projectId, appId: cache.appId),
    );
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(cache.toJson()),
      flush: true,
    );
  }

  @override
  Future<Map<String, Object?>> getReport({
    required String reportName,
    int pageSize = 25,
    String filterJson = '',
    String pageToken = '',
  }) async {
    final name = reportName.trim();
    if (name.isEmpty) {
      throw const FormatException('Report name 不能为空');
    }
    final uri = buildFirebaseCrashReportGetUri(
      reportName: name,
      pageSize: pageSize,
      filterJson: filterJson,
      pageToken: pageToken,
    );
    return _authorizedGet(uri);
  }

  @override
  Future<FirebaseCrashIssue> getIssue({required String issueName}) async {
    final name = issueName.trim();
    if (name.isEmpty) {
      throw const FormatException('Issue name 不能为空');
    }
    final uri = buildFirebaseCrashIssueGetUri(issueName: name);
    return FirebaseCrashIssue.fromJson(await _authorizedGet(uri));
  }

  @override
  Future<FirebaseCrashQueryResult<FirebaseCrashEvent>> listEvents({
    required String projectId,
    required String appId,
    String issueId = '',
    String filterJson = '',
    int pageSize = 10,
    String pageToken = '',
  }) async {
    final uri = buildFirebaseCrashEventsListUri(
      projectId: projectId,
      appId: appId,
      issueId: issueId,
      filterJson: filterJson,
      pageSize: pageSize,
      pageToken: pageToken,
    );
    final data = await _authorizedGet(uri);
    final events = [
      for (final item in (data['events'] as List? ?? const []))
        if (item is Map) FirebaseCrashEvent.fromJson(item),
    ];
    return FirebaseCrashQueryResult<FirebaseCrashEvent>(
      items: events,
      raw: data,
      nextPageToken: data['nextPageToken']?.toString() ?? '',
    );
  }

  @override
  Future<String> buildBugfixContext({
    required String projectId,
    required String appId,
    String issueName = '',
    String issueId = '',
    String repositoryPath = '',
    int eventPageSize = 10,
  }) async {
    FirebaseCrashIssue? issue;
    if (issueName.trim().isNotEmpty) {
      issue = await getIssue(issueName: issueName);
      if (issueId.trim().isEmpty) issueId = issue.id;
    }

    if (issue == null && issueId.trim().isEmpty) {
      final records = projectId.trim().isEmpty || appId.trim().isEmpty
          ? <FirebaseCrashRecord>[]
          : (await listCrashRecords(
              projectId: projectId,
              appId: appId,
              pageSize: eventPageSize,
            )).items;
      final sourceHints = _findLikelySourceFiles(
        repositoryPath: repositoryPath,
        rawValues: <Object?>[for (final record in records) record.raw],
      );
      return firebaseCrashContextText(
        issue: null,
        records: records,
        events: const [],
        sourceHints: sourceHints,
      );
    }

    final events = projectId.trim().isEmpty || appId.trim().isEmpty
        ? <FirebaseCrashEvent>[]
        : (await listEvents(
            projectId: projectId,
            appId: appId,
            issueId: issueId,
            pageSize: eventPageSize,
          )).items;

    final sourceHints = _findLikelySourceFiles(
      repositoryPath: repositoryPath,
      rawValues: <Object?>[
        if (issue != null) issue.raw,
        for (final event in events) event.raw,
      ],
    );

    return firebaseCrashContextText(
      issue: issue,
      events: events,
      sourceHints: sourceHints,
    );
  }

  Future<Map<String, Object?>> _authorizedGet(Uri uri) async {
    final token = await _resolveAccessToken();
    final request = await _client
        .getUrl(uri)
        .timeout(const Duration(seconds: 20));
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/json')
      ..set(HttpHeaders.authorizationHeader, 'Bearer ${token.token}');
    final response = await request.close().timeout(const Duration(seconds: 45));
    final body = await utf8.decoder.bind(response).join();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Firebase Crashlytics HTTP ${response.statusCode}: $body',
        uri: uri,
      );
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const FormatException('Firebase 响应根节点不是对象');
    }
    return _jsonObjectMap(decoded);
  }

  Future<FirebaseAccessToken> _resolveAccessToken() async {
    final cached = _accessToken;
    if (cached != null && cached.isFresh) return cached;
    final credential = _credential ?? await loadCachedCredential();
    if (credential == null) {
      throw const FormatException('未导入 Firebase Service Account JSON');
    }

    final assertion = await _buildSignedJwt(credential);
    final uri = Uri.https('oauth2.googleapis.com', '/token');
    final request = await _client
        .postUrl(uri)
        .timeout(const Duration(seconds: 20));
    final body = Uri(
      queryParameters: {
        'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        'assertion': assertion,
      },
    ).query;
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/json')
      ..set(HttpHeaders.contentTypeHeader, 'application/x-www-form-urlencoded')
      ..set(HttpHeaders.contentLengthHeader, utf8.encode(body).length);
    request.write(body);

    final response = await request.close().timeout(const Duration(seconds: 45));
    final responseBody = await utf8.decoder.bind(response).join();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Firebase OAuth HTTP ${response.statusCode}: $responseBody',
        uri: uri,
      );
    }
    final decoded = jsonDecode(responseBody);
    if (decoded is! Map) {
      throw const FormatException('Firebase OAuth 响应根节点不是对象');
    }
    final accessToken = decoded['access_token']?.toString() ?? '';
    if (accessToken.isEmpty) {
      throw const FormatException('Firebase OAuth 响应缺少 access_token');
    }
    final expiresIn = _jsonInt(decoded['expires_in']);
    final token = FirebaseAccessToken(
      token: accessToken,
      expiresAt: DateTime.now().add(
        Duration(seconds: expiresIn <= 0 ? 3600 : expiresIn),
      ),
    );
    _accessToken = token;
    return token;
  }

  Future<String> _buildSignedJwt(
    FirebaseServiceAccountCredential credential,
  ) async {
    final issuedAt = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final header = {
      'alg': 'RS256',
      'typ': 'JWT',
      'kid': credential.privateKeyId,
    };
    final claims = {
      'iss': credential.clientEmail,
      'scope': _scope,
      'aud': 'https://oauth2.googleapis.com/token',
      'iat': issuedAt,
      'exp': issuedAt + 3600,
    };
    final signingInput = '${_base64UrlJson(header)}.${_base64UrlJson(claims)}';
    final signature = await _signWithOpenSsl(
      signingInput,
      credential.privateKey,
    );
    return '$signingInput.${_base64UrlBytes(signature)}';
  }

  Future<List<int>> _signWithOpenSsl(String input, String privateKey) async {
    final directory = await Directory.systemTemp.createTemp('xwtool-firebase-');
    try {
      final dataFile = File('${directory.path}/data.txt');
      final keyFile = File('${directory.path}/private.pem');
      await dataFile.writeAsString(input, flush: true);
      await keyFile.writeAsString(privateKey, flush: true);

      final result = await Process.run(
        '/usr/bin/openssl',
        ['dgst', '-sha256', '-sign', keyFile.path, dataFile.path],
        stdoutEncoding: null,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) {
        throw ProcessException(
          '/usr/bin/openssl',
          ['dgst', '-sha256', '-sign', '<private-key>', '<jwt-data>'],
          result.stderr,
          result.exitCode,
        );
      }
      final stdout = result.stdout;
      if (stdout is List<int>) return stdout;
      throw const FormatException('openssl 签名输出不是二进制数据');
    } finally {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
  }
}

int _compareCrashReportPriority(
  FirebaseCrashReport left,
  FirebaseCrashReport right,
) {
  return _crashReportPriority(right).compareTo(_crashReportPriority(left));
}

int _crashReportPriority(FirebaseCrashReport report) {
  final text =
      '${report.name} ${report.displayName} ${report.raw['usage'] ?? ''}'
          .toLowerCase();
  var score = 0;
  if (text.contains('issue')) score += 4;
  if (text.contains('crash')) score += 3;
  if (text.contains('fatal')) score += 2;
  if (text.contains('top')) score += 1;
  return score;
}

String _base64UrlJson(Map<String, Object> json) {
  return _base64UrlBytes(utf8.encode(jsonEncode(json)));
}

String _base64UrlBytes(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

String _cachedServiceAccountPath() {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  return '$home/Library/Application Support/XWTool/FirebaseCrash/service_account.json';
}

String _cachedCrashRecordsPath({
  required String projectId,
  required String appId,
}) {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  final fileName =
      'crash_records_${_safeCacheFileName(projectId)}_${_safeCacheFileName(appId)}.json';
  return '$home/Library/Application Support/XWTool/FirebaseCrash/$fileName';
}

String _safeCacheFileName(String value) {
  return value.trim().replaceAll(RegExp(r'[^0-9A-Za-z_.-]+'), '_');
}

List<String> _findLikelySourceFiles({
  required String repositoryPath,
  required List<Object?> rawValues,
}) {
  final repository = Directory(_expandHome(repositoryPath.trim()));
  if (repositoryPath.trim().isEmpty || !repository.existsSync()) {
    return const [];
  }

  final basenames = _extractSourceBasenames(rawValues).toSet();
  if (basenames.isEmpty) return const [];

  final matches = <String>[];
  final ignoredDirectories = {
    'build',
    '.git',
    'Pods',
    '.dart_tool',
    'DerivedData',
  };
  for (final entity in repository.listSync(
    recursive: true,
    followLinks: false,
  )) {
    if (matches.length >= 20) break;
    if (entity is! File) continue;
    final segments = path.split(entity.path);
    if (segments.any(ignoredDirectories.contains)) continue;
    if (basenames.contains(path.basename(entity.path))) {
      matches.add(entity.path);
    }
  }
  matches.sort();
  return matches;
}

Iterable<String> _extractSourceBasenames(List<Object?> rawValues) sync* {
  final sourcePattern = RegExp(
    r'[\w.+-]+\.(?:dart|swift|m|mm|h|kt|java|cc|cpp|c|js|ts)',
  );
  void visit(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        visit(entry.key);
        visit(entry.value);
      }
      return;
    }
    if (value is Iterable) {
      for (final item in value) {
        visit(item);
      }
      return;
    }
    final text = value?.toString() ?? '';
    for (final match in sourcePattern.allMatches(text)) {
      final file = match.group(0);
      if (file != null) {
        _sourceBasenameBuffer.add(path.basename(file));
      }
    }
  }

  _sourceBasenameBuffer.clear();
  for (final value in rawValues) {
    visit(value);
  }
  yield* _sourceBasenameBuffer;
  _sourceBasenameBuffer.clear();
}

final _sourceBasenameBuffer = <String>[];

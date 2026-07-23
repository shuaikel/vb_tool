part of '../main.dart';

class WeeklyReportService {
  Future<WeeklyReportResult> generate({
    required String repositoryInput,
    required String scheduleFileInput,
    required String gitAuthor,
    required String scheduleOwner,
    bool useAiSummary = false,
    WeeklyAiProvider aiProvider = WeeklyAiProvider.openAiCompatible,
    String aiApiKey = '',
    String aiBaseUrl = '',
    String aiModel = '',
    DateTime? now,
  }) async {
    final range = currentNaturalWeekRange(now ?? DateTime.now());
    final repositories = parseWeeklyReportRepositoryInput(repositoryInput);
    final scheduleFiles = parseWeeklyReportFileInput(scheduleFileInput);
    if (repositories.isEmpty && scheduleFiles.isEmpty) {
      throw const FormatException('请至少填写一个仓库或排期表路径');
    }

    final commits = <WeeklyGitCommit>[];
    final logs = <String>[];
    for (final repository in repositories) {
      final repoPath = await _resolveRepository(repository);
      final project = _projectNameFromRepository(repository, repoPath);
      final projectCommits = await _readGitCommits(
        repositoryPath: repoPath,
        project: project,
        range: range,
        author: gitAuthor.trim().isEmpty ? 'shuaike' : gitAuthor.trim(),
      );
      commits.addAll(projectCommits);
      logs.add('[$project] ${projectCommits.length} commits from $repoPath');
    }

    final schedules = <WeeklyScheduleItem>[];
    for (final filePath in scheduleFiles) {
      final resolvedPath = _expandHome(filePath);
      final file = File(resolvedPath);
      if (!await file.exists()) {
        throw FileSystemException('排期表不存在', resolvedPath);
      }
      final bytes = await file.readAsBytes();
      final ownerKeyword = scheduleOwner.trim().isEmpty
          ? '帅科'
          : scheduleOwner.trim();
      if (resolvedPath.toLowerCase().endsWith('.xlsx')) {
        schedules.addAll(
          parseWeeklyScheduleXlsxBytes(
            bytes,
            sourceName: resolvedPath,
            ownerKeyword: ownerKeyword,
          ),
        );
      } else {
        final content = utf8.decode(bytes, allowMalformed: true);
        schedules.addAll(
          parseWeeklyScheduleTable(
            content,
            sourceName: resolvedPath,
            ownerKeyword: ownerKeyword,
          ),
        );
      }
    }

    final localResult = buildWeeklyReportResult(
      range: range,
      commits: commits,
      schedules: schedules,
    );
    final aiText = useAiSummary && _hasWeeklyAiConfig(aiProvider, aiApiKey)
        ? await _generateAiSummary(
            provider: aiProvider,
            apiKey: aiApiKey.trim(),
            baseUrl: aiBaseUrl.trim().isEmpty
                ? weeklyAiProviderDefaultBaseUrl(aiProvider)
                : aiBaseUrl.trim(),
            model: aiModel.trim().isEmpty
                ? weeklyAiProviderDefaultModel(aiProvider)
                : aiModel.trim(),
            range: range,
            projects: localResult.projects,
          )
        : null;
    return WeeklyReportResult(
      range: localResult.range,
      projects: localResult.projects,
      text: aiText?.trim().isNotEmpty == true
          ? aiText!.trim()
          : localResult.text,
      rawLog: [
        ...logs,
        if (aiText?.trim().isNotEmpty == true) '[AI] 使用模型生成最终周报',
        localResult.rawLog,
      ].where((line) => line.isNotEmpty).join('\n'),
    );
  }

  Future<String> _generateAiSummary({
    required WeeklyAiProvider provider,
    required String apiKey,
    required String baseUrl,
    required String model,
    required WeeklyReportRange range,
    required List<WeeklyProjectReport> projects,
  }) async {
    final systemPrompt = '你是资深研发周报助手。请输出简洁中文周报，只做归纳，不要逐条罗列提交，不要编造未提供的信息。';
    final userPrompt = buildWeeklyAiSummaryContext(
      range: range,
      projects: projects,
    );
    switch (provider) {
      case WeeklyAiProvider.openAiCompatible:
        return _generateOpenAiCompatibleSummary(
          apiKey: apiKey,
          baseUrl: baseUrl,
          model: model,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
        );
      case WeeklyAiProvider.anthropicClaude:
        return _generateAnthropicSummary(
          apiKey: apiKey,
          baseUrl: baseUrl,
          model: model,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
        );
      case WeeklyAiProvider.opencodeCli:
        return _generateOpencodeSummary(
          command: baseUrl.trim().isEmpty ? 'opencode' : baseUrl.trim(),
          model: model,
          userPrompt: '$systemPrompt\n\n$userPrompt',
        );
    }
  }

  bool _hasWeeklyAiConfig(WeeklyAiProvider provider, String apiKey) {
    if (provider == WeeklyAiProvider.opencodeCli) return true;
    return apiKey.trim().isNotEmpty;
  }

  Future<String> _generateOpenAiCompatibleSummary({
    required String apiKey,
    required String baseUrl,
    required String model,
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final uri = _responsesUri(baseUrl);
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      final payload = {
        'model': model,
        'input': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
      };
      request.write(jsonEncode(payload));
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'AI 总结请求失败：HTTP ${response.statusCode} $body',
          uri: uri,
        );
      }
      final json = jsonDecode(body);
      if (json is! Map) {
        throw const FormatException('AI 总结响应不是 JSON 对象');
      }
      final text = parseWeeklyAiResponseText(json);
      if (text.trim().isEmpty) {
        throw const FormatException('AI 总结响应中没有文本内容');
      }
      return text;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _generateAnthropicSummary({
    required String apiKey,
    required String baseUrl,
    required String model,
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final uri = _anthropicMessagesUri(baseUrl);
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.headers.set('x-api-key', apiKey);
      request.headers.set('anthropic-version', '2023-06-01');
      final payload = {
        'model': model,
        'max_tokens': 1600,
        'system': systemPrompt,
        'messages': [
          {'role': 'user', 'content': userPrompt},
        ],
      };
      request.write(jsonEncode(payload));
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Claude 总结请求失败：HTTP ${response.statusCode} $body',
          uri: uri,
        );
      }
      final json = jsonDecode(body);
      if (json is! Map) {
        throw const FormatException('Claude 总结响应不是 JSON 对象');
      }
      final text = parseWeeklyAnthropicResponseText(json);
      if (text.trim().isEmpty) {
        throw const FormatException('Claude 总结响应中没有文本内容');
      }
      return text;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _generateOpencodeSummary({
    required String command,
    required String model,
    required String userPrompt,
  }) async {
    final result = await Process.run(
      command,
      buildWeeklyOpencodeArguments(model: model, prompt: userPrompt),
    );
    final output = [
      result.stdout.toString().trim(),
      result.stderr.toString().trim(),
    ].where((value) => value.isNotEmpty).join('\n');
    if (result.exitCode != 0) {
      throw ProcessException(command, const [], output, result.exitCode);
    }
    if (result.stdout.toString().trim().isEmpty) {
      throw const FormatException('opencode 没有输出周报文本');
    }
    return result.stdout.toString().trim();
  }

  Uri _responsesUri(String baseUrl) {
    final normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final url = normalized.endsWith('/responses')
        ? normalized
        : '$normalized/responses';
    return Uri.parse(url);
  }

  Uri _anthropicMessagesUri(String baseUrl) {
    final normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final url = normalized.endsWith('/messages')
        ? normalized
        : '$normalized/messages';
    return Uri.parse(url);
  }

  Future<String> _resolveRepository(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('仓库地址不能为空');
    }

    final localPath = _expandHome(trimmed);
    final localDirectory = Directory(localPath);
    if (await Directory('${localDirectory.path}/.git').exists()) {
      return localDirectory.path;
    }

    if (!_looksLikeRemoteRepository(trimmed)) {
      throw FileSystemException('本地 Git 仓库不存在', localPath);
    }

    final cacheRoot = Directory(
      '${Directory.systemTemp.path}/xw_tool_weekly_report_repos',
    );
    if (!await cacheRoot.exists()) {
      await cacheRoot.create(recursive: true);
    }
    final target = Directory(
      '${cacheRoot.path}/${_repositoryCacheName(trimmed)}',
    );
    if (await Directory('${target.path}/.git').exists()) {
      await _runGit(['-C', target.path, 'fetch', '--all', '--prune']);
      return target.path;
    }

    await _runGit(['clone', '--quiet', trimmed, target.path]);
    return target.path;
  }

  Future<List<WeeklyGitCommit>> _readGitCommits({
    required String repositoryPath,
    required String project,
    required WeeklyReportRange range,
    required String author,
  }) async {
    final result = await _runGit([
      '-C',
      repositoryPath,
      'log',
      '--since=${range.start.toIso8601String()}',
      '--before=${range.endExclusive.toIso8601String()}',
      '--author=$author',
      '--date=short',
      r'--pretty=format:%H%x1f%an%x1f%ae%x1f%ad%x1f%s%x1e',
    ]);
    return parseWeeklyGitLogOutput(project: project, output: result.stdout);
  }

  Future<_WeeklyProcessOutput> _runGit(List<String> args) async {
    final result = await Process.run('git', args);
    if (result.exitCode != 0) {
      final output = [
        if (result.stdout.toString().trim().isNotEmpty)
          result.stdout.toString().trim(),
        if (result.stderr.toString().trim().isNotEmpty)
          result.stderr.toString().trim(),
      ].join('\n');
      throw ProcessException('git', args, output, result.exitCode);
    }
    return _WeeklyProcessOutput(
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
    );
  }

  bool _looksLikeRemoteRepository(String value) {
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('git@') ||
        value.contains(':');
  }

  String _repositoryCacheName(String value) {
    return value
        .replaceAll(RegExp(r'\.git$'), '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  String _projectNameFromRepository(String input, String resolvedPath) {
    final source = _looksLikeRemoteRepository(input) ? input : resolvedPath;
    var name = source.split('/').where((part) => part.isNotEmpty).last;
    if (name.endsWith('.git')) {
      name = name.substring(0, name.length - 4);
    }
    if (name.contains(':')) {
      name = name.split(':').last;
    }
    return name.isEmpty ? '未命名项目' : name;
  }
}

class _WeeklyProcessOutput {
  const _WeeklyProcessOutput({required this.stdout, required this.stderr});

  final String stdout;
  final String stderr;
}

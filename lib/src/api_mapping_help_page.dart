part of '../main.dart';

class ApiMappingHelpPage extends StatelessWidget {
  const ApiMappingHelpPage({super.key});

  static const _repositoryUrl =
      'https://cnb.cool/toponegames/xuanwu/tec_coder/flutter_api_mapping_tool';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('接口映射使用指南'),
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ApiMappingHelpIntro(),
                  SizedBox(height: 28),
                  _ApiMappingHelpSection(
                    icon: Icons.route_rounded,
                    title: '快速流程',
                    children: [
                      _ApiMappingHelpStep(
                        number: 1,
                        title: '更新本地接口库',
                        description: '点击“从 Git 仓库更新”，拉取远端 develop 分支的最新接口契约。',
                      ),
                      _ApiMappingHelpStep(
                        number: 2,
                        title: '选择 Flutter 项目',
                        description: '在“项目与生成配置”中选择目标项目根目录，并检查 App 标识、版本及输出路径。',
                      ),
                      _ApiMappingHelpStep(
                        number: 3,
                        title: '配置接口依赖',
                        description: '从“接口库”选择契约加入项目，设置接口映射名；需要时再调整字段类型和自定义参数。',
                      ),
                      _ApiMappingHelpStep(
                        number: 4,
                        title: '初始化或同步生成',
                        description: '新项目首次接入点击“初始化”；已存在配置的项目点击“同步生成”。',
                      ),
                      _ApiMappingHelpStep(
                        number: 5,
                        title: '检查生成结果',
                        description: '查看生成文件和变更报告；需要人工复核时可导出完整字段映射。',
                        isLast: true,
                      ),
                    ],
                  ),
                  _ApiMappingHelpSection(
                    icon: Icons.cloud_sync_rounded,
                    title: '更新本地接口库',
                    children: [
                      _ApiMappingHelpParagraph(
                        text: '工具会浅克隆下方仓库的 develop 分支，验证契约后导入本地缓存：',
                      ),
                      _ApiMappingHelpCode(text: _repositoryUrl),
                      _ApiMappingHelpNote(
                        text: '更新失败时，先确认当前机器可访问 CNB，且 Git 凭据对该仓库有读取权限。',
                      ),
                    ],
                  ),
                  _ApiMappingHelpSection(
                    icon: Icons.hub_outlined,
                    title: '远端仓库接口维护',
                    children: [
                      _ApiMappingHelpParagraph(
                        text:
                            '以下流程面向 flutter_api_mapping_tool 仓库维护者。接口契约来自后端 Swagger v2 JSON，应通过同步脚本统一生成，不要在业务项目中自行创建或修改未验证的 contract。',
                      ),
                      _ApiMappingHelpSubheading(title: '新增接口'),
                      _ApiMappingHelpBullet(
                        title: '1. 确认 Swagger',
                        text:
                            '确保新接口已发布到后端 Swagger v2 文档，并获取最新 v2-api-docs JSON 文件。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '2. 生成契约',
                        text:
                            '在 flutter_api_mapping_tool 仓库 develop 分支执行同步命令。脚本会生成新接口 YAML，并更新接口对照表和内置字段模板。',
                      ),
                      _ApiMappingHelpCode(
                        text:
                            'dart run tool/sync_swagger_contracts.dart \\\n  --swagger /path/to/v2-api-docs.json',
                      ),
                      _ApiMappingHelpBullet(
                        title: '3. 复核产物',
                        text:
                            '在 contracts/endpoints/ENDPOINT_CONTRACTS.md 中查找新接口，检查 YAML 的 endpoint、请求字段、响应类型和响应字段；对提取例外需同时复核 EXTRACTION_EXCEPTIONS.md。',
                      ),
                      _ApiMappingHelpSubheading(title: '接口字段更新'),
                      _ApiMappingHelpBullet(
                        title: '1. 更新 Swagger JSON',
                        text:
                            '后端新增、删除或修改请求/响应字段后，重新获取完整 Swagger v2 JSON，并再次执行同一生成命令。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '2. 核对差异',
                        text:
                            '重点检查脚本输出的 REQUEST_DIFF、相关 contract YAML 及 legacy_mapping.csv。请求和响应字段的 required 由生成规则统一维护，不应手工改为 true。',
                      ),
                      _ApiMappingHelpSubheading(title: '提交前检查与发布'),
                      _ApiMappingHelpCode(
                        text:
                            'dart run tool/sync_swagger_contracts.dart \\\n  --swagger /path/to/v2-api-docs.json \\\n  --check',
                      ),
                      _ApiMappingHelpBullet(
                        title: '1. 检查改动',
                        text:
                            '确认提交包含契约 YAML、ENDPOINT_CONTRACTS.md、EXTRACTION_EXCEPTIONS.md 及 legacy_mapping.csv 等脚本实际更新的产物。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '2. 发布 develop',
                        text:
                            '按团队仓库流程将改动合并到 develop。发布后，XWTool 才能通过“从 Git 仓库更新”获取这次契约变更。',
                      ),
                      _ApiMappingHelpSubheading(title: '业务项目跟进'),
                      _ApiMappingHelpBullet(
                        title: '新增接口',
                        text:
                            '在 XWTool 更新本地接口库，从“接口库”找到新 contract，设置映射名并加入项目，然后执行“同步生成”。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '字段更新',
                        text:
                            '更新本地接口库后，调整项目 appVersion 并执行“同步生成”；检查变更报告、新增字段映射和生成的 Dart 定义，再提交项目代码。',
                      ),
                      _ApiMappingHelpNote(
                        text:
                            '仅点击“从 Git 仓库更新”只会更新 XWTool 本地契约库；还需对目标项目执行“同步生成”，变更才会进入项目配置和 Dart 代码。',
                      ),
                    ],
                  ),
                  _ApiMappingHelpSection(
                    icon: Icons.playlist_add_check_circle_rounded,
                    title: '初始化与同步生成',
                    children: [
                      _ApiMappingHelpBullet(
                        title: '初始化',
                        text:
                            '创建 tool/api_mapping 下的 app_contract.yaml、字段映射 lock、神策与后端埋点 lock 及初始模板。仅用于首次接入或明确需要重建配置时。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '同步生成',
                        text: '保留现有配置和映射结果，按当前契约与项目依赖生成 Dart 接口参数、神策定义和后端埋点定义。',
                      ),
                      _ApiMappingHelpNote(
                        text:
                            '检测到 app_contract.yaml 时，初始化会默认停止覆盖；日常接口变更请使用“同步生成”。',
                      ),
                    ],
                  ),
                  _ApiMappingHelpSection(
                    icon: Icons.schema_rounded,
                    title: '接口契约与字段映射',
                    children: [
                      _ApiMappingHelpBullet(
                        title: '项目依赖',
                        text: '管理项目已选接口、映射名、字段类型和自定义参数。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '接口库',
                        text: '浏览本地契约，查看请求字段和响应模型，并将所需接口追加到项目。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '导出字段映射',
                        text:
                            '生成 parameter_mapping_export.csv，用于复核标准字段与项目字段的完整对应关系。',
                      ),
                    ],
                  ),
                  _ApiMappingHelpSection(
                    icon: Icons.shield_outlined,
                    title: '历史映射与冲突处理',
                    children: [
                      _ApiMappingHelpParagraph(
                        text:
                            '同步前会对比当前 lock 与项目内历史 CSV 映射。无冲突的历史映射会自动补入，避免旧字段名在同步后变化。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '保留当前映射',
                        text: '以 lock 中已经生效的字段名为准。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '使用历史 CSV 映射',
                        text: '以项目原有 CSV 字段名为准。',
                      ),
                      _ApiMappingHelpNote(
                        text: '冲突处理前工具会备份现有配置；如果无法确认字段归属，请先取消并与接口维护人确认。',
                      ),
                    ],
                  ),
                  _ApiMappingHelpSection(
                    icon: Icons.troubleshoot_rounded,
                    title: '常见问题',
                    showDivider: false,
                    children: [
                      _ApiMappingHelpBullet(
                        title: '提示未找到 app_contract.yaml',
                        text: '新项目请先完成初始化，再执行同步生成。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '本地接口库不是最新',
                        text: '先点击“从 Git 仓库更新”，确认更新结果中的契约数量和仓库 revision。',
                      ),
                      _ApiMappingHelpBullet(
                        title: '生成后字段名不符合预期',
                        text: '检查冲突选择、parameter_alias.lock.yaml 和导出的字段映射文件。',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ApiMappingHelpIntro extends StatelessWidget {
  const _ApiMappingHelpIntro();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '从契约更新到 Dart 代码生成',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF202124),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '用于管理 Flutter 项目的接口依赖、字段映射和埋点定义，并保护已上线项目的历史字段名。',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            height: 1.6,
            color: const Color(0xFF5F6368),
          ),
        ),
      ],
    );
  }
}

class _ApiMappingHelpSection extends StatelessWidget {
  const _ApiMappingHelpSection({
    required this.icon,
    required this.title,
    required this.children,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDivider) const Divider(height: 40),
        Row(
          children: [
            Icon(icon, size: 21, color: const Color(0xFF1A73E8)),
            const SizedBox(width: 10),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF202124),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    );
  }
}

class _ApiMappingHelpStep extends StatelessWidget {
  const _ApiMappingHelpStep({
    required this.number,
    required this.title,
    required this.description,
    this.isLast = false,
  });

  final int number;
  final String title;
  final String description;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFE8F0FE),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                color: Color(0xFF1967D2),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: const Color(0xFF5F6368),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ApiMappingHelpParagraph extends StatelessWidget {
  const _ApiMappingHelpParagraph({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          height: 1.55,
          color: const Color(0xFF3C4043),
        ),
      ),
    );
  }
}

class _ApiMappingHelpSubheading extends StatelessWidget {
  const _ApiMappingHelpSubheading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: const Color(0xFF202124),
        ),
      ),
    );
  }
}

class _ApiMappingHelpBullet extends StatelessWidget {
  const _ApiMappingHelpBullet({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 7),
            child: Icon(Icons.circle, size: 6, color: Color(0xFF5F6368)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$title：',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: text),
                ],
              ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.55,
                color: const Color(0xFF3C4043),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ApiMappingHelpCode extends StatelessWidget {
  const _ApiMappingHelpCode({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2F7),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFDADCE0)),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'Menlo',
          fontSize: 12,
          height: 1.5,
          color: Color(0xFF202124),
        ),
      ),
    );
  }
}

class _ApiMappingHelpNote extends StatelessWidget {
  const _ApiMappingHelpNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F0FE),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: Color(0xFF1967D2),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                height: 1.5,
                color: const Color(0xFF174EA6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

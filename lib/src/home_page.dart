part of '../main.dart';

class FeatureEntry {
  const FeatureEntry({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.builder,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final WidgetBuilder builder;
}

const _features = <FeatureEntry>[
  FeatureEntry(
    title: '发布工作台',
    subtitle: '本地打包 · 站点发布 · 备份与回滚',
    icon: Icons.cloud_upload_outlined,
    accent: Color(0xFF00796B),
    builder: _buildWebDeployPage,
  ),
  FeatureEntry(
    title: 'TTS 转录',
    subtitle: '语音生成工具',
    icon: Icons.record_voice_over_rounded,
    accent: Color(0xFF1A73E8),
    builder: _buildTtsPage,
  ),
  FeatureEntry(
    title: 'gemini tts 生成',
    subtitle: 'Gemini 语音生成',
    icon: Icons.auto_awesome_rounded,
    accent: Color(0xFF9334E6),
    builder: _buildGeminiTtsPage,
  ),
  FeatureEntry(
    title: '国内 TTS',
    subtitle: '千问 · MiniMax · 豆包',
    icon: Icons.spatial_audio_rounded,
    accent: Color(0xFF00897B),
    builder: _buildDomesticTtsPage,
  ),
  FeatureEntry(
    title: 'Gemini 图片生成',
    subtitle: '文生图与图片修改',
    icon: Icons.image_rounded,
    accent: Color(0xFF0B8043),
    builder: _buildGeminiImagePage,
  ),
  FeatureEntry(
    title: 'Flutter IPA 分析',
    subtitle: '版本识别与归档',
    icon: Icons.find_in_page_rounded,
    accent: Color(0xFF546E7A),
    builder: _buildFlutterIpaAnalysisPage,
  ),
  FeatureEntry(
    title: 'Firebase Crash',
    subtitle: 'Crashlytics MCP Bridge',
    icon: Icons.bug_report_rounded,
    accent: Color(0xFFFF7043),
    builder: _buildFirebaseCrashPage,
  ),
  FeatureEntry(
    title: 'Firebase dSYM 上传',
    subtitle: 'Crashlytics 符号表',
    icon: Icons.upload_file_rounded,
    accent: Color(0xFFFF8A00),
    builder: _buildFirebaseDsymUploadPage,
  ),
  FeatureEntry(
    title: 'ASR 时间戳',
    subtitle: '文本时间戳生成',
    icon: Icons.graphic_eq_rounded,
    accent: Color(0xFF34A853),
    builder: _buildAsrPage,
  ),
  FeatureEntry(
    title: 'IPA 安装',
    subtitle: '真机和模拟器安装',
    icon: Icons.install_mobile_rounded,
    accent: Color(0xFFEA4335),
    builder: _buildIpaInstallPage,
  ),
  FeatureEntry(
    title: 'IPA 提取',
    subtitle: 'Apple Configurator 缓存',
    icon: Icons.inventory_2_rounded,
    accent: Color(0xFF0B8043),
    builder: _buildConfiguratorIpaExtractPage,
  ),
  FeatureEntry(
    title: 'IPA 重签名',
    subtitle: '证书重签 · 剔除扩展',
    icon: Icons.verified_user_rounded,
    accent: Color(0xFF00897B),
    builder: _buildIpaResignPage,
  ),
  FeatureEntry(
    title: '本地 OCR',
    subtitle: 'Apple Vision 图片识别',
    icon: Icons.document_scanner_rounded,
    accent: Color(0xFF00A1A7),
    builder: _buildIosOcrPage,
  ),
  FeatureEntry(
    title: '图片纠偏',
    subtitle: 'OpenCV Deskew',
    icon: Icons.crop_rotate_rounded,
    accent: Color(0xFF795548),
    builder: _buildImageDeskewPage,
  ),
  FeatureEntry(
    title: '视频模糊叠加',
    subtitle: 'FFmpeg 视频效果',
    icon: Icons.movie_filter_rounded,
    accent: Color(0xFFF9AB00),
    builder: _buildVideoBlurOverlayPage,
  ),
  FeatureEntry(
    title: 'Lottie 转换',
    subtitle: 'dotLottie 打包 · 可选 WebP',
    icon: Icons.animation_rounded,
    accent: Color(0xFFD81B60),
    builder: _buildLottieConverterPage,
  ),
  FeatureEntry(
    title: '图片转 WebP',
    subtitle: '批量压缩 · 保留透明通道',
    icon: Icons.photo_size_select_large_rounded,
    accent: Color(0xFF00ACC1),
    builder: _buildImageWebpPage,
  ),
  FeatureEntry(
    title: '接口映射生成',
    subtitle: 'API/埋点映射工具',
    icon: Icons.account_tree_rounded,
    accent: Color(0xFF5E35B1),
    builder: _buildApiMappingPage,
  ),
];

Widget _buildTtsPage(BuildContext context) => const TtsPage();

Widget _buildWebDeployPage(BuildContext context) => const WebDeployPage();

Widget _buildGeminiTtsPage(BuildContext context) => const GeminiTtsPage();

Widget _buildDomesticTtsPage(BuildContext context) => const DomesticTtsPage();

Widget _buildGeminiImagePage(BuildContext context) => const GeminiImagePage();

Widget _buildFlutterIpaAnalysisPage(BuildContext context) =>
    const FlutterIpaAnalysisPage();

Widget _buildFirebaseCrashPage(BuildContext context) => FirebaseCrashPage();

Widget _buildFirebaseDsymUploadPage(BuildContext context) =>
    const FirebaseDsymUploadPage();

Widget _buildAsrPage(BuildContext context) => const AsrPage();

Widget _buildIpaInstallPage(BuildContext context) => const IpaInstallPage();

Widget _buildConfiguratorIpaExtractPage(BuildContext context) =>
    const ConfiguratorIpaExtractPage();

Widget _buildIpaResignPage(BuildContext context) => const IpaResignPage();

Widget _buildIosOcrPage(BuildContext context) => const IosOcrPage();

Widget _buildImageDeskewPage(BuildContext context) => const ImageDeskewPage();

Widget _buildVideoBlurOverlayPage(BuildContext context) =>
    const VideoBlurOverlayPage();

Widget _buildLottieConverterPage(BuildContext context) =>
    const LottieConverterPage();

Widget _buildImageWebpPage(BuildContext context) => const ImageWebpPage();

Widget _buildApiMappingPage(BuildContext context) => const ApiMappingPage();

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width >= 900 ? 48.0 : 20.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('XW Tool'),
        centerTitle: false,
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            20,
            horizontalPadding,
            32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '工具箱',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF202124),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '选择一个功能开始执行',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF5F6368),
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: GridView.builder(
                  itemCount: _features.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisExtent: 152,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                  ),
                  itemBuilder: (context, index) {
                    return FeatureTile(feature: _features[index]);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FeatureTile extends StatelessWidget {
  const FeatureTile({required this.feature, super.key});

  final FeatureEntry feature;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: feature.builder,
              settings: RouteSettings(name: feature.title),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: feature.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(feature.icon, color: feature.accent, size: 26),
              ),
              const Spacer(),
              Text(
                feature.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF202124),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                feature.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5F6368)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

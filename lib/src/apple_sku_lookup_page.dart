part of '../main.dart';

class AppleSkuLookupPage extends StatefulWidget {
  const AppleSkuLookupPage({super.key});

  @override
  State<AppleSkuLookupPage> createState() => _AppleSkuLookupPageState();
}

class _AppleSkuLookupPageState extends State<AppleSkuLookupPage> {
  final _skuController = TextEditingController();
  final _service = AppleSkuLookupService();

  bool _isLoading = false;
  AppleSkuLookupResult? _result;
  String? _error;

  @override
  void dispose() {
    _skuController.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _result = null;
      _error = null;
    });

    try {
      final ids = parseAppleSkuInput(_skuController.text);
      final result = await _service.lookup(ids);
      if (!mounted) return;
      setState(() => _result = result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apple SKU 查询'),
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isWide ? 48 : 20,
            20,
            isWide ? 48 : 20,
            32,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionCard(title: 'SKU 列表', child: _buildInputSection()),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      MacButton(
                        onPressed: _isLoading ? null : _lookup,
                        icon: _isLoading
                            ? Icons.hourglass_top_rounded
                            : Icons.cloud_download_rounded,
                        label: _isLoading ? '查询中' : '查询',
                        filled: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    _StatusPanel(
                      icon: Icons.error_rounded,
                      color: const Color(0xFFD93025),
                      title: '查询失败',
                      message: _error!,
                    ),
                  if (_result != null) _buildResultSection(_result!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MacFieldBlock(
          label: 'Product IDs',
          icon: Icons.list_alt_rounded,
          child: MacTextField(
            controller: _skuController,
            enabled: !_isLoading,
            minLines: 8,
            maxLines: 12,
            placeholder:
                'com.example.product.monthly\ncom.example.product.yearly',
          ),
        ),
        const SizedBox(height: 12),
        const _InlineInfo(
          icon: Icons.info_rounded,
          color: Color(0xFF5F6368),
          text: 'StoreKit 仅返回当前 Bundle ID 在 App Store Connect 配置的商品。',
        ),
      ],
    );
  }

  Widget _buildResultSection(AppleSkuLookupResult result) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusPanel(
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF188038),
          title: '查询完成',
          message: formatAppleSkuLookupSummary(result),
        ),
        const SizedBox(height: 14),
        for (final item in result.items) ...[
          _AppleSkuResultTile(item: item),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _AppleSkuResultTile extends StatelessWidget {
  const _AppleSkuResultTile({required this.item});

  final AppleSkuInfo item;

  @override
  Widget build(BuildContext context) {
    final color = item.found
        ? const Color(0xFF188038)
        : const Color(0xFFD93025);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  item.found
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  color: color,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SelectableText(
                    item.id,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF202124),
                    ),
                  ),
                ),
              ],
            ),
            if (item.found) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (item.type.isNotEmpty)
                    _MetaChip(icon: Icons.category_rounded, label: item.type),
                  if (item.displayPrice.isNotEmpty)
                    _MetaChip(
                      icon: Icons.payments_rounded,
                      label: item.displayPrice,
                    ),
                  if (item.subscriptionPeriod.isNotEmpty)
                    _MetaChip(
                      icon: Icons.calendar_month_rounded,
                      label: item.subscriptionPeriod,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _AppleSkuLine(label: '名称', value: item.displayName),
              _AppleSkuLine(label: '描述', value: item.description),
              _AppleSkuLine(label: '价格', value: item.price),
            ],
          ],
        ),
      ),
    );
  }
}

class _AppleSkuLine extends StatelessWidget {
  const _AppleSkuLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF5F6368),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF202124)),
            ),
          ),
        ],
      ),
    );
  }
}

part of '../main.dart';

class DomesticTtsVoicePicker extends StatefulWidget {
  const DomesticTtsVoicePicker({
    required this.provider,
    required this.voices,
    required this.selectedId,
    super.key,
  });
  final DomesticTtsProvider provider;
  final List<DomesticVoice> voices;
  final String selectedId;
  @override
  State<DomesticTtsVoicePicker> createState() => _DomesticTtsVoicePickerState();
}

class _DomesticTtsVoicePickerState extends State<DomesticTtsVoicePicker> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _category = '全部';
  late final _voices = <DomesticVoice>[
    if (widget.selectedId.isNotEmpty &&
        !widget.voices.any((voice) => voice.id == widget.selectedId))
      widget.provider == DomesticTtsProvider.doubao
          ? (DoubaoVoiceCatalog.find(widget.selectedId)?.voiceModel ??
                DomesticVoice(
                  id: widget.selectedId,
                  name: widget.selectedId,
                  category: '当前选择',
                ))
          : DomesticVoice(
              id: widget.selectedId,
              name: widget.selectedId,
              category: '当前选择',
            ),
    ...widget.voices,
  ];
  late final _categories = [
    '全部',
    ...{
      for (final voice in _voices)
        ...voice.category
            .split(',')
            .map((s) => s.trim().replaceAll('教学场景', '教育场景'))
            .where((s) => s.isNotEmpty),
    },
  ];
  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filterChanged() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final filtered = _voices
        .where(
          (voice) =>
              (_category == '全部' ||
                  voice.category
                      .split(',')
                      .map((s) => s.trim().replaceAll('教学场景', '教育场景'))
                      .contains(_category)) &&
              '${voice.name} ${voice.id} ${voice.description} ${voice.languages.join(' ')} ${voice.gender}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.provider.label} · 音色选择'),
        backgroundColor: const Color(0xFFF8FAFD),
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MacTextField(
                    controller: _search,
                    placeholder: '搜索名称、音色 ID、语言或描述',
                    keyOverride: const Key('domestic-voice-search'),
                  ),
                  const SizedBox(height: 12),
                  MacPopupField(
                    value: _category,
                    items: [
                      for (final category in _categories)
                        MacPopupItem(category, category),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        _category = value;
                        _filterChanged();
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '音色 ${filtered.length} / ${_voices.length} · 音色与语言是否可用以合成响应为准',
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              _voices.isEmpty
                                  ? '暂无系统音色，请返回配置页点击获取系统音色。'
                                  : '没有匹配的音色',
                            ),
                          )
                        : ListView.separated(
                            controller: _scroll,
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final voice = filtered[index];
                              return ListTile(
                                isThreeLine: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                title: Text(voice.name),
                                subtitle: Text(
                                  '${voice.id}\n${voice.category} · ${voice.languages.join(' / ')}\n${voice.description}',
                                ),
                                trailing: voice.id == widget.selectedId
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Color(0xFF00897B),
                                      )
                                    : null,
                                onTap: () => Navigator.of(context).pop(voice),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(_filterChanged);
  }
}

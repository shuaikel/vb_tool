part of 'domestic_tts_catalog.dart';

class DoubaoVoice {
  const DoubaoVoice(
    this.speaker,
    this.name,
    this.category,
    this.languages, {
    this.sourceUrl = DoubaoVoiceCatalog.sourceUrl,
    this.languageDescription = '',
    this.accentDescription = '',
    this.capabilities = '',
    this.inferenceMode = '',
    this.note = '',
    this.tags = '',
  });
  final String speaker;
  final String name;
  final String category;
  final List<String> languages;
  final String sourceUrl;
  final String languageDescription;
  final String accentDescription;
  final String capabilities;
  final String inferenceMode;
  final String note;
  final String tags;
  String get identifier => speaker;
  String get description => [
    category,
    '语言：${languageDescription.isNotEmpty
        ? languageDescription
        : languages.isEmpty
        ? '以服务端合成结果为准'
        : languages.join(' / ')}',
    if (accentDescription.isNotEmpty) '口音：$accentDescription',
    if (capabilities.isNotEmpty) '特性：$capabilities',
    if (inferenceMode.isNotEmpty) '推荐模式：$inferenceMode',
    if (tags.isNotEmpty) tags,
    if (note.isNotEmpty) note,
    speaker,
  ].join('\n');

  bool matches(String query, String scene) =>
      (scene == '全部' ||
          category
              .split(',')
              .map((value) => value.trim().replaceAll('教学场景', '教育场景'))
              .contains(scene)) &&
      '$name $speaker $description ${languages.join(' ')}'
          .toLowerCase()
          .contains(query.trim().toLowerCase());

  DomesticVoice get voiceModel => DomesticVoice(
    id: speaker,
    name: name,
    description: description,
    category: category,
    languages: languages,
  );
}

/// Published TTS 2.0 voices; metadata never acts as an availability allowlist.
class DoubaoVoiceCatalog {
  static const sourceUrl =
      'https://docs.volcengine.com/docs/DoubaoVoice/Tonelist-1?lang=zh';
  static const snapshotDate = '2026-09-22';
  static const defaultVoice = 'zh_female_vv_uranus_bigtts';
  static const voices = _doubaoVoices;

  // Preserve saved speaker IDs and their cache identity. Old voices are lookup
  // only; the picker adds the user's saved voice alongside the current catalog.
  static const _legacyVoices = <DoubaoVoice>[
    DoubaoVoice(
      'zh_male_dayi_saturn_bigtts',
      '大壹（旧版）',
      '视频配音',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'zh_female_mizai_saturn_bigtts',
      '黑猫侦探社咪仔（旧版）',
      '视频配音',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'zh_female_jitangnv_saturn_bigtts',
      '鸡汤女（旧版）',
      '视频配音',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'zh_female_meilinvyou_saturn_bigtts',
      '魅力女友（旧版）',
      '视频配音',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'zh_female_santongyongns_saturn_bigtts',
      '流畅女声（旧版）',
      '视频配音',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'zh_male_ruyayichen_saturn_bigtts',
      '儒雅逸辰（旧版）',
      '视频配音',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'ICL_zh_female_keainvsheng_tob',
      '可爱女生（旧版）',
      '角色扮演',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'ICL_zh_female_tiaopigongzhu_tob',
      '调皮公主（旧版）',
      '角色扮演',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'ICL_zh_male_shuanglangshaonian_tob',
      '爽朗少年（旧版）',
      '角色扮演',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'ICL_zh_male_tiancaitongzhuo_tob',
      '天才同桌（旧版）',
      '角色扮演',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
    DoubaoVoice(
      'zh_female_xueayi_saturn_bigtts',
      '儿童绘本（旧版）',
      '有声阅读',
      [],
      note: '保留已保存的旧版 ID，是否可用以服务端返回为准。可在列表选择新版音色。',
    ),
  ];
  static DoubaoVoice? find(String identifier) =>
      voices.where((voice) => voice.identifier == identifier).firstOrNull ??
      _legacyVoices
          .where((voice) => voice.identifier == identifier)
          .firstOrNull;
}

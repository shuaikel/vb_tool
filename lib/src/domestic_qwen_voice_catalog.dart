part of 'domestic_tts_catalog.dart';

class QwenVoiceGroup {
  const QwenVoiceGroup(
    this.title,
    this.voices, {
    this.model = QwenVoiceCatalog.model,
  });
  final String title;
  final List<DomesticVoice> voices;
  final String model;
}

/// All 3.1 Flash system voices and the nine bilingual 3.0 Flash voices.
/// https://help.aliyun.com/zh/model-studio/qwen-audio-tts-voice-list
/// Verified 2026-09-21. Each group carries its required model.
class QwenVoiceCatalog {
  static const model = 'qwen-audio-3.1-tts-flash';
  static const flash30Model = 'qwen-audio-3.0-tts-flash';
  static const defaultVoice = 'longyuan_v3.1';
  static const groups = <QwenVoiceGroup>[
    QwenVoiceGroup('多语种与方言', [
      _QwenSystemVoice('longanhuan_v3.1', '千问 · 龙安欢', 'female', '多语言系统音色', [
        'ja',
        'ko',
        'fr',
        'de',
        'pt',
        'it',
        'vi',
        'id',
      ]),
      _QwenSystemVoice('longanlingxin_v3.1', '千问 · 龙安灵心', 'female', '多语言系统音色', [
        'ja',
        'ko',
        'fr',
        'de',
        'pt',
        'it',
        'vi',
        'id',
      ]),
      _QwenSystemVoice('longanfengyue_v3.1', '千问 · 龙安风悦', 'female', '多语言系统音色', [
        'ja',
        'ko',
        'fr',
        'de',
        'pt',
        'it',
        'vi',
        'id',
      ]),
      _QwenSystemVoice('xunanchuan', '千问 · 许南川', 'male', '多语言系统音色', [
        'ja',
        'ko',
        'fr',
        'de',
        'pt',
        'it',
        'vi',
        'id',
      ]),
    ]),
    QwenVoiceGroup('精品中文', [
      _QwenSystemVoice('yuxiaoyun_v3.1', '千问 · 于小云', 'female', '元气、亲切、自然', [
        'zh',
      ]),
      _QwenSystemVoice('qiaoxiaojiao_v3.1', '千问 · 乔小娇', 'female', '俏丽、可爱', [
        'zh',
      ]),
      _QwenSystemVoice('luxiaoyan_v3.1', '千问 · 陆小燕', 'female', '明亮、清亮', ['zh']),
      _QwenSystemVoice('xiaxiaochen_v3.1', '千问 · 夏小晨', 'female', '元气、明亮', [
        'zh',
      ]),
      _QwenSystemVoice('anmingyuan_v3.1', '千问 · 安明远', 'male', '清亮、自然', ['zh']),
      _QwenSystemVoice('wenhuaiqing_v3.1', '千问 · 温怀清', 'female', '清亮、柔和', [
        'zh',
      ]),
      _QwenSystemVoice('anxiaolan_v3.1', '千问 · 安小岚', 'female', '清甜、纯净', ['zh']),
      _QwenSystemVoice('xuruyuan_v3.1', '千问 · 许如远', 'female', '细腻、柔和', ['zh']),
      _QwenSystemVoice('xieshurou_v3.1', '千问 · 谢舒柔', 'female', '柔和、自然、知性', [
        'zh',
      ]),
      _QwenSystemVoice('yianning_v3.1', '千问 · 易安宁', 'female', '气声、亲切、口音特别', [
        'zh',
      ]),
      _QwenSystemVoice('baiqinglan_v3.1', '千问 · 白清岚', 'female', '明亮、清纯', [
        'zh',
      ]),
      _QwenSystemVoice('xuyuyuan_v3.1', '千问 · 许玉远', 'female', '知性、成熟、质感', [
        'zh',
      ]),
      _QwenSystemVoice('anruorou_v3.1', '千问 · 安若柔', 'female', '气声、知性', ['zh']),
      _QwenSystemVoice('wenhuaizhi_v3.1', '千问 · 闻怀之', 'female', '稳重、成熟', [
        'zh',
      ]),
      _QwenSystemVoice('xiaoxingzhi_v3.1', '千问 · 萧行之', 'female', '端庄、贵气', [
        'zh',
      ]),
      _QwenSystemVoice('guyunshu_v3.1', '千问 · 顾云舒', 'female', '成熟、稳重', ['zh']),
      _QwenSystemVoice('huozhuoshi_v3.1', '千问 · 霍拙石', 'male', '清亮', ['zh']),
      _QwenSystemVoice('yeqinghe_v3.1', '千问 · 叶清禾', 'female', '亲切、温柔', ['zh']),
      _QwenSystemVoice('yunhuanhuan_v3.1', '千问 · 云欢欢', 'female', '高亢、热情', [
        'zh',
      ]),
      _QwenSystemVoice('xuxiaoqiao_v3.1', '千问 · 徐小俏', 'female', '自然、俏皮', [
        'zh',
      ]),
      _QwenSystemVoice('baianran_v3.1', '千问 · 白安然', 'female', '低沉、浑厚、气声', [
        'zh',
      ]),
      _QwenSystemVoice('xuyanchu_v3.1', '千问 · 许言初', 'female', '沉稳、磁性', ['zh']),
      _QwenSystemVoice('chujingchuan_v3.1', '千问 · 楚景川', 'male', '浑厚、爽朗', [
        'zh',
      ]),
      _QwenSystemVoice('guxiaoran_v3.1', '千问 · 顾小然', 'female', '邻家姐姐', ['zh']),
      _QwenSystemVoice('yezhiqing_v3.1', '千问 · 叶知晴', 'female', '轻快、自然', ['zh']),
      _QwenSystemVoice('lingxinglang_v3.1', '千问 · 凌星朗', 'female', '活泼、元气', [
        'zh',
      ]),
      _QwenSystemVoice('andi_v3.1', '千问 · 安迪', 'male', 'ABC口音', ['zh']),
      _QwenSystemVoice('anyuqing_v3.1', '千问 · 安语晴', 'female', '甜妹', ['zh']),
    ]),
    QwenVoiceGroup('精品英文', [
      _QwenSystemVoice('Emily_v3.1', '千问 · Emily', 'female', '英式女声', ['en']),
      _QwenSystemVoice('Luna_v3.1', '千问 · Luna', 'female', '英式女声', ['en']),
      _QwenSystemVoice('Eric_v3.1', '千问 · Eric', 'male', '英式男声', ['en']),
      _QwenSystemVoice('Luca_v3.1', '千问 · Luca', 'male', '英式男声', ['en']),
      _QwenSystemVoice('Abby_v3.1', '千问 · Abby', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Annie_v3.1', '千问 · Annie', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Ava_v3.1', '千问 · Ava', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Beth_v3.1', '千问 · Beth', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Betty_v3.1', '千问 · Betty', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Cally_v3.1', '千问 · Cally', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Cindy_v3.1', '千问 · Cindy', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Donna_v3.1', '千问 · Donna', 'female', '美式女声', ['en']),
      _QwenSystemVoice('Andy_v3.1', '千问 · Andy', 'male', '美式男声', ['en']),
      _QwenSystemVoice('Brian_v3.1', '千问 · Brian', 'male', '美式男声', ['en']),
      _QwenSystemVoice('David_v3.1', '千问 · David', 'male', '美式男声', ['en']),
    ]),
    QwenVoiceGroup('其他系统音色', [
      _QwenSystemVoice(
        'longanyuanfei_v3.1',
        '千问 · 龙安元妃',
        'female',
        '高傲妃子音 · 社交陪伴',
        ['zh'],
      ),
      _QwenSystemVoice(
        'longjielidou_v3.1',
        '千问 · 龙杰力豆',
        'male',
        '天真男童音 · 儿童陪伴',
        ['zh'],
      ),
      _QwenSystemVoice(
        'longanlingxi_v3.1',
        '千问 · 龙安灵希',
        'female',
        '可爱甜美音 · 社交陪伴',
        ['zh'],
      ),
      _QwenSystemVoice('longhuohuo_v3.1', '千问 · 龙火火', 'male', '顽皮少年音 · 角色音', [
        'zh',
      ]),
      _QwenSystemVoice('longyingtao_v3.1', '千问 · 龙应桃', 'female', '温柔淡定女 · 客服', [
        'zh',
      ]),
      _QwenSystemVoice('longanya_v3.1', '千问 · 龙安雅', 'female', '高雅气质女 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longwan_v3.1', '千问 · 龙婉', 'female', '细腻柔声女 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longxing_v3.1', '千问 · 龙星', 'female', '温婉邻家女 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longhua_v3.1', '千问 · 龙华', 'female', '元气甜美女 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longhan_v3.1', '千问 · 龙寒', 'male', '温暖痴情男 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longanzhi_v3.1', '千问 · 龙安智', 'male', '睿智轻熟男 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longzhe_v3.1', '千问 · 龙哲', 'male', '呆板大暖男 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('longanyang_v3.1', '千问 · 龙安洋', 'male', '阳光大男孩 · 社交陪伴', [
        'zh',
      ]),
      _QwenSystemVoice('libai_v3.1', '千问 · 李白', 'male', '古代诗仙男 · 诗词朗诵', ['zh']),
      _QwenSystemVoice('longling_v3.1', '千问 · 龙铃', 'female', '稚气呆板女 · 童声', [
        'zh',
      ]),
      _QwenSystemVoice('longniuniu_v3.1', '千问 · 龙牛牛', 'male', '阳光男童声 · 儿童有声书', [
        'zh',
      ]),
      _QwenSystemVoice(
        'longshanshan_v3.1',
        '千问 · 龙闪闪',
        'male',
        '戏剧化童声 · 儿童有声书',
        ['zh'],
      ),
      _QwenSystemVoice(
        'longpaopao_v3.1',
        '千问 · 龙泡泡',
        'female',
        '飞天泡泡音 · 儿童陪伴',
        ['zh'],
      ),
      _QwenSystemVoice(
        'loongstella_v3.1',
        '千问 · loongstella',
        'female',
        '飒爽利落女 · 新闻播报',
        ['zh'],
      ),
      _QwenSystemVoice('longyuan_v3.1', '千问 · 龙媛', 'female', '温暖治愈 · 有声书', [
        'zh',
      ]),
      _QwenSystemVoice('longmiao_v3.1', '千问 · 龙妙', 'female', '抑扬顿挫 · 有声书', [
        'zh',
      ]),
      _QwenSystemVoice('longsanshu_v3.1', '千问 · 龙三叔', 'male', '沉稳质感 · 有声书', [
        'zh',
      ]),
      _QwenSystemVoice('longanli_v3.1', '千问 · 龙安莉', 'female', '利落从容女 · 语音助手', [
        'zh',
      ]),
      _QwenSystemVoice('longanwen_v3.1', '千问 · 龙安温', 'female', '优雅知性女 · 语音助手', [
        'zh',
      ]),
      _QwenSystemVoice('longanlang_v3.1', '千问 · 龙安朗', 'male', '清爽利落男 · 语音助手', [
        'zh',
      ]),
      _QwenSystemVoice(
        'longxiaoxia_v3.1',
        '千问 · 龙小夏',
        'female',
        '沉稳权威女 · 语音助手',
        ['zh'],
      ),
      _QwenSystemVoice('longanchong_v3.1', '千问 · 龙安冲', 'male', '激情推销男 · 直播带货', [
        'zh',
      ]),
    ]),
    QwenVoiceGroup('3.0 Flash · 中英双语', [
      _QwenSystemVoice(
        'longanfengyue',
        '千问 · 龙安风悦（3.0）',
        'female',
        '自然亲切 · 社交陪伴',
        ['zh', 'en'],
      ),
      _QwenSystemVoice(
        'longanyuanfei',
        '千问 · 龙安元妃（3.0）',
        'female',
        '高傲妃子 · 社交陪伴',
        ['zh', 'en'],
      ),
      _QwenSystemVoice(
        'longanlingxi',
        '千问 · 龙安灵希（3.0）',
        'female',
        '可爱甜美 · 社交陪伴',
        ['zh', 'en'],
      ),
      _QwenSystemVoice(
        'longanxiaoxin',
        '千问 · 龙安小昕（3.0）',
        'female',
        '亲切活泼 · 社交陪伴',
        ['zh', 'en'],
      ),
      _QwenSystemVoice('longanhuan_v3.6', '千问 · 龙安欢（3.0）', 'female', '社交陪伴', [
        'zh',
        'en',
      ]),
      _QwenSystemVoice(
        'longjielidou_v3.6',
        '千问 · 龙杰力豆（3.0）',
        'male',
        '天真男童 · 儿童陪伴',
        ['zh', 'en'],
      ),
      _QwenSystemVoice(
        'longpaopao_v3.6',
        '千问 · 龙泡泡（3.0）',
        'female',
        '软糯可爱 · 儿童陪伴',
        ['zh', 'en'],
      ),
      _QwenSystemVoice(
        'longhuohuo_v3.6',
        '千问 · 龙火火（3.0）',
        'male',
        '顽皮少年 · 角色音',
        ['zh', 'en'],
      ),
      _QwenSystemVoice(
        'longchuanshu_v3.6',
        '千问 · 龙川叔（3.0）',
        'male',
        '川普大叔 · 角色音',
        ['zh', 'en'],
      ),
    ], model: flash30Model),
  ];

  // A getter also picks up catalog changes after hot reload.
  static Iterable<DomesticVoice> get voices =>
      groups.expand((group) => group.voices);
  static DomesticVoice? find(String id) =>
      voices.where((voice) => voice.identifier == id).firstOrNull;
  static QwenVoiceGroup groupFor(String id) => groups.firstWhere(
    (group) => group.voices.any((voice) => voice.identifier == id),
  );
  static String modelFor(String id) => groupFor(id).model;
}

class _QwenSystemVoice extends DomesticVoice {
  const _QwenSystemVoice(
    String identifier,
    String name,
    String gender,
    String feature,
    List<String> languages,
  ) : super(
        id: identifier,
        name: name,
        gender: gender,
        description: feature,
        languages: languages,
      );
}

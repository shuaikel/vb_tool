// Voice metadata migrated from AIListen. Catalogs describe voices; they do not
// restrict provider language or speaker capabilities.
part 'domestic_qwen_voice_catalog.dart';
part 'domestic_doubao_voice_catalog.dart';
part 'domestic_doubao_voice_data.dart';

class DomesticVoice {
  const DomesticVoice({
    required this.id,
    required this.name,
    this.description = '',
    this.category = '',
    this.languages = const [],
    this.gender = 'unknown',
  });
  final String id;
  final String name;
  final String description;
  final String category;
  final List<String> languages;
  final String gender;
  String get identifier => id;
}

const miniMaxLanguageLabels = {
  'auto': '自动识别',
  'Chinese': '中文',
  'Chinese,Yue': '粤语',
  'English': '英语',
  'Japanese': '日语',
  'Korean': '韩语',
  'French': '法语',
  'German': '德语',
  'Spanish': '西班牙语',
  'Portuguese': '葡萄牙语',
  'Italian': '意大利语',
  'Russian': '俄语',
  'Arabic': '阿拉伯语',
  'Vietnamese': '越南语',
  'Indonesian': '印尼语',
  'Thai': '泰语',
  'Turkish': '土耳其语',
  'Dutch': '荷兰语',
  'Ukrainian': '乌克兰语',
  'Polish': '波兰语',
  'Romanian': '罗马尼亚语',
  'Greek': '希腊语',
  'Czech': '捷克语',
  'Finnish': '芬兰语',
  'Hindi': '印地语',
  'Bulgarian': '保加利亚语',
  'Danish': '丹麦语',
  'Hebrew': '希伯来语',
  'Malay': '马来语',
  'Persian': '波斯语',
  'Slovak': '斯洛伐克语',
  'Swedish': '瑞典语',
  'Croatian': '克罗地亚语',
  'Filipino': '菲律宾语',
  'Hungarian': '匈牙利语',
  'Norwegian': '挪威语',
  'Slovenian': '斯洛文尼亚语',
  'Catalan': '加泰罗尼亚语',
  'Nynorsk': '新挪威语',
  'Tamil': '泰米尔语',
  'Afrikaans': '南非荷兰语',
};

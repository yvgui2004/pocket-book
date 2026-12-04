import '../models.dart';

/// 触发 AI 解析的判断结果。
class AiDecision {
  final bool needed;
  final String? reason;
  const AiDecision(this.needed, [this.reason]);

  const AiDecision.skip() : needed = false, reason = null;
}

/// 时间词：名称里出现这些，说明正则很可能把整句话当成了品名。
/// 只保留「会改变日期」的词——「下午茶」这类时段词是正常品名，不该触发。
final RegExp _timeWords = RegExp(
  r'今天|昨天|前天|大前天|上周|这周|本周|下周|上个?月|本月|上个月|'
  r'\d{1,2}\s*月\s*\d{1,2}\s*[日号]|\d{1,2}\s*[日号]',
);

/// 分摊词：涉及总额/人均，正则只取一个数字，语义会错。
final RegExp _splitWords = RegExp(r'一共|总共|合计|人均|每人|AA|aa|分摊|平摊|平分');

/// 本地解析可信吗？不可信时交给模型。
///
/// 触发依据不是「解析失败」，而是「解析得太自信」——
/// 「昨天和同事吃火锅一共258」会被正则解析成 name=昨天和同事吃火锅一共、amount=258。
AiDecision shouldUseAi(String text, List<ParseItem> items) {
  final input = text.trim();
  if (input.isEmpty) return const AiDecision.skip();

  if (items.any((i) => !i.ok)) {
    return const AiDecision(true, 'has_unparsed');
  }

  for (final item in items) {
    if (_timeWords.hasMatch(item.name)) {
      return const AiDecision(true, 'time');
    }
    if (_splitWords.hasMatch(item.name)) {
      return const AiDecision(true, 'split');
    }
    if (RegExp(r'\d').hasMatch(item.name)) {
      return const AiDecision(true, 'digit_in_name');
    }
    if (item.name.runes.length > 12) {
      return const AiDecision(true, 'long_name');
    }
  }

  if (input.runes.length > 20 && items.length == 1) {
    return const AiDecision(true, 'long_sentence');
  }

  return const AiDecision.skip();
}

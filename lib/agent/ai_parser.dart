import 'dart:convert';

import '../models.dart';
import 'ai_client.dart';
import 'ai_config.dart';
import 'prompt.dart';

class AiParseException implements Exception {
  final String message;
  const AiParseException(this.message);

  @override
  String toString() => message;
}

/// 配置缺失（没填 Key 等）。这类错误不退回正则，避免把错账记上。
class AiConfigException implements Exception {
  final String message;
  const AiConfigException(this.message);

  @override
  String toString() => message;
}

/// 可替换的解析器接口，测试时注入假实现。
abstract class AiParser {
  Future<List<DraftEntry>> parse(String text, {required DateTime today});
}

class CloudAiParser implements AiParser {
  final AiClient client;
  final AiConfig config;
  final String apiKey;

  CloudAiParser({
    required this.client,
    required this.config,
    required this.apiKey,
  });

  @override
  Future<List<DraftEntry>> parse(String text, {required DateTime today}) async {
    final content = await client.complete(
      config: config,
      apiKey: apiKey,
      system: buildSystemPrompt(today),
      user: text,
    );
    return parseAiResponse(content, today: today);
  }
}

/// 把模型返回的文本校验成草稿。任一字段不合法就整体失败，绝不跳过坏条目。
List<DraftEntry> parseAiResponse(String raw, {required DateTime today}) {
  final jsonText = _extractJson(raw);
  dynamic decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException {
    throw const AiParseException('AI 返回的不是 JSON');
  }
  if (decoded is! Map) throw const AiParseException('AI 返回的结构不对');

  final items = decoded['items'];
  if (items is! List || items.isEmpty) {
    throw const AiParseException('没有识别出金额');
  }
  if (items.length > 20) {
    throw const AiParseException('一次最多记 20 笔');
  }

  final todayDate = DateTime(today.year, today.month, today.day);
  final earliest = todayDate.subtract(const Duration(days: 365));
  final latest = todayDate;
  final out = <DraftEntry>[];

  for (final item in items) {
    if (item is! Map) throw const AiParseException('条目格式不对');

    final rawName = item['name'];
    if (rawName is! String) throw const AiParseException('条目缺少名称');
    final name = rawName.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isEmpty) throw const AiParseException('条目缺少名称');
    if (name.runes.length > 30) {
      throw const AiParseException('条目名称太长');
    }

    final rawAmount = item['amount'];
    if (rawAmount is! num) throw const AiParseException('条目缺少金额');
    final amount = (rawAmount.toDouble() * 100).round() / 100;
    if (amount <= 0 || amount > 1000000) {
      throw const AiParseException('金额不合法');
    }

    DateTime date;
    final rawDate = item['date'];
    if (rawDate == null || (rawDate is String && rawDate.trim().isEmpty)) {
      date = todayDate;
    } else if (rawDate is String) {
      final parsed = DateTime.tryParse(rawDate.trim());
      if (parsed == null) throw const AiParseException('日期格式不对');
      date = DateTime(parsed.year, parsed.month, parsed.day);
      if (date.isBefore(earliest) || date.isAfter(latest)) {
        throw const AiParseException('日期超出范围');
      }
    } else {
      throw const AiParseException('日期格式不对');
    }

    var note = item['note'];
    String? cleanNote;
    if (note is String) {
      final n = note.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (n.isNotEmpty) {
        cleanNote = String.fromCharCodes(n.runes.take(60));
      }
    }

    out.add(
      DraftEntry(
        name: name,
        amount: amount,
        date: date,
        note: cleanNote,
        source: 'ai',
      ),
    );
  }

  return out;
}

String _extractJson(String raw) {
  var s = raw.trim();
  if (s.startsWith('```')) {
    final firstNewline = s.indexOf('\n');
    if (firstNewline >= 0) s = s.substring(firstNewline + 1);
    if (s.trimRight().endsWith('```')) {
      s = s.trimRight();
      s = s.substring(0, s.length - 3);
    }
  }
  final start = s.indexOf('{');
  final end = s.lastIndexOf('}');
  if (start < 0 || end <= start) {
    throw const AiParseException('AI 没有返回 JSON');
  }
  return s.substring(start, end + 1);
}

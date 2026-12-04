import 'dart:convert';
import 'dart:io';

import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/ai_parser.dart';

/// 联网跑 golden set，手动执行，不进 CI。
///
///   POCKET_BOOK_AI_KEY=sk-... dart run tools/agent_eval.dart
///
/// 可选：POCKET_BOOK_AI_BASE_URL、POCKET_BOOK_AI_MODEL。
Future<void> main(List<String> args) async {
  final key = Platform.environment['POCKET_BOOK_AI_KEY']?.trim();
  if (key == null || key.isEmpty) {
    stderr.writeln('缺少 POCKET_BOOK_AI_KEY，跳过联网评测。');
    exitCode = 2;
    return;
  }

  final baseUrl = Platform.environment['POCKET_BOOK_AI_BASE_URL'] ??
      AiConfig.deepseek.baseUrl;
  final model =
      Platform.environment['POCKET_BOOK_AI_MODEL'] ?? AiConfig.deepseek.model;
  final path = args.isNotEmpty ? args.first : 'test/fixtures/agent_golden.jsonl';
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('找不到 $path');
    exitCode = 2;
    return;
  }

  final parser = CloudAiParser(
    client: AiClient(),
    config: AiConfig(baseUrl: baseUrl, model: model),
    apiKey: key,
  );

  var total = 0;
  var exact = 0;
  var matchedFields = 0;
  var totalFields = 0;
  final failures = <String>[];

  for (final line in await file.readAsLines()) {
    if (line.trim().isEmpty) continue;
    final c = jsonDecode(line) as Map<String, dynamic>;
    final id = c['id'] as String? ?? '?';
    final input = c['input'] as String;
    final today = DateTime.parse(c['today'] as String);
    final expect = (c['expect'] as List).cast<Map<String, dynamic>>();
    total++;
    totalFields += expect.length * 3;

    try {
      final drafts = await parser.parse(input, today: today);
      var ok = drafts.length == expect.length;
      for (var i = 0; i < drafts.length && i < expect.length; i++) {
        final e = expect[i];
        final nameOk = drafts[i].name == e['name'];
        final amountOk =
            (drafts[i].amount - (e['amount'] as num).toDouble()).abs() < 0.005;
        final dateOk = drafts[i].date == DateTime.parse(e['date'] as String);
        if (nameOk) matchedFields++;
        if (amountOk) matchedFields++;
        if (dateOk) matchedFields++;
        if (!nameOk || !amountOk || !dateOk) ok = false;
      }
      if (ok) {
        exact++;
      } else {
        failures.add('$id  $input\n'
            '  期望 $expect\n'
            '  实际 ${drafts.map((d) => '${d.name}/${d.amount}/${_day(d.date)}').toList()}');
      }
    } catch (e) {
      failures.add('$id  $input\n  失败：$e');
    }
  }

  for (final f in failures) {
    stdout.writeln(f);
    stdout.writeln();
  }
  stdout.writeln('条数完全一致：$exact/$total');
  stdout.writeln(
      '字段准确率：${(matchedFields / (totalFields == 0 ? 1 : totalFields) * 100).toStringAsFixed(1)}%');
  if (exact < total) exitCode = 1;
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

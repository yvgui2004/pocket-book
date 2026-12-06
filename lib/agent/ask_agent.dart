import 'dart:convert';

import '../models.dart';
import 'ai_client.dart';
import 'ai_config.dart';
import 'tools.dart';

class ToolRun {
  final String name;
  final Map<String, dynamic> result;

  const ToolRun(this.name, this.result);
}

class AskAnswer {
  final String text;
  final List<ToolRun> runs;

  /// 模型起草、等待用户确认的记账草稿。
  final List<DraftEntry> drafts;

  const AskAnswer(this.text, this.runs, [this.drafts = const []]);
}

/// 问答 + 起草：模型选工具 → 本地执行 → 模型组织答案。
/// 最多 3 轮工具调用；add_entries 只生成草稿，落库由界面确认。
class AskAgent {
  final AiClient _client;

  AskAgent({AiClient? client}) : _client = client ?? AiClient();

  Future<AskAnswer> ask({
    required String question,
    required AiConfig config,
    required String apiKey,
    required LedgerTools tools,
    int maxRounds = 3,
  }) async {
    final q = question.trim();
    if (q.isEmpty) throw const AiException('先输入一个问题');

    final messages = <ChatMessage>[
      ChatMessage.system(_systemPrompt(tools.app.today)),
      ChatMessage.user(q),
    ];
    final runs = <ToolRun>[];

    for (var round = 0; round <= maxRounds; round++) {
      final reply = await _client.chat(
        config: config,
        apiKey: apiKey,
        messages: messages,
        tools: LedgerTools.definitions,
      );

      if (reply.toolCalls.isEmpty) {
        final text = reply.content?.trim() ?? '';
        if (text.isEmpty) throw const AiException('没查出结果，换个问法试试');
        return AskAnswer(text, runs, List.unmodifiable(tools.pending));
      }
      if (round == maxRounds) break;

      messages.add(
        ChatMessage.assistant(
          content: reply.content,
          toolCalls: reply.toolCalls,
        ),
      );
      for (final call in reply.toolCalls) {
        final result = _runTool(tools, call);
        runs.add(ToolRun(call.name, result));
        messages.add(
          ChatMessage.tool(toolCallId: call.id, content: jsonEncode(result)),
        );
        if (runs.length >= 8) break;
      }
      if (runs.length >= 8) break;
    }

    throw const AiException('查了几轮还没结论，换个问法试试');
  }

  Map<String, dynamic> _runTool(LedgerTools tools, ToolCall call) {
    try {
      final raw = call.argumentsJson.trim();
      final decoded = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw);
      if (decoded is! Map) return {'error': '参数格式不对'};
      final args = decoded.map((k, v) => MapEntry(k.toString(), v));
      return tools.execute(call.name, args);
    } on ToolException catch (e) {
      return {'error': e.message};
    } on FormatException {
      return {'error': '参数不是合法 JSON'};
    } catch (_) {
      return {'error': '工具执行失败'};
    }
  }

  String _systemPrompt(DateTime today) =>
      '''
你是记账 App 的账本助手。今天是 ${Entry.dateKey(today)}。

你可以调用工具查询本机账本，回答用户关于自己花销的问题。规则：
1. 先判断问题的时间范围，调用工具取数；不要凭印象或常识编数字。
2. 本 App 的「本周」按每月 1/8/15/22/29 日分段，每段 7 天，月底不足 7 天也算一段。
3. 问“花了多少/日均”用 ledger_summary；问某类东西用 ledger_search 或 ledger_top_names；问“还剩多少/本周额度”用 budget_status。
4. 金额单位是元。回答用简体中文，先给结论，再给关键数字，控制在两三句话内。
5. 工具结果为空就直接说这段时间没有记录，不要猜。
6. 像正常人说话，不要提工具名、JSON，也不要说“根据工具返回”。
7. 用户明确要求记账时，用 add_entries 起草 1-5 条；它不会直接写入，调用后要说“已经准备好，确认后才会记上”，不能说已经记好。用户没给金额就先问，不要猜。
8. 返现、返利、退款、立减、满减、优惠、抵扣不是单独支出：要从同一句对应的支出里扣掉，amount 填实际净支出，note 里保留原句片段。例如“烤肉饭14元，返现5元”要起草 amount 为 9 的「烤肉饭」。净额不大于 0 的这笔不起草。
9. 除 add_entries 外你只能查询，不能改账、删账。普通问题和查账不要调用 add_entries。
''';
}

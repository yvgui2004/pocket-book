import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/ask_agent.dart';
import 'package:pocket_book/agent/tools.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';

class FakeClient extends AiClient {
  final List<ChatReply> replies;
  final List<List<ChatMessage>> seen = [];
  int _next = 0;

  FakeClient(this.replies)
    : super(httpClient: MockClient((_) async => http.Response('{}', 500)));

  @override
  Future<ChatReply> chat({
    required AiConfig config,
    required String apiKey,
    required List<ChatMessage> messages,
    List<Map<String, dynamic>>? tools,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    seen.add(List.of(messages));
    if (_next >= replies.length) throw const AiException('没有更多回复');
    return replies[_next++];
  }
}

void main() {
  LedgerTools fixedTools() {
    final app = AppState(clock: () => DateTime(2026, 12, 4, 12));
    app.budget = 1200;
    app.entries = [
      Entry(id: 1, name: '食堂', amount: 300, date: DateTime(2026, 12, 1)),
      Entry(id: 2, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
      Entry(id: 3, name: '火锅', amount: 258, date: DateTime(2026, 12, 4)),
    ];
    return LedgerTools(app);
  }

  Future<AskAnswer> askWith(
    FakeClient client,
    String question, {
    LedgerTools? tools,
  }) {
    return AskAgent(client: client).ask(
      question: question,
      config: AiConfig.deepseek,
      apiKey: 'test-key',
      tools: tools ?? fixedTools(),
    );
  }

  test('模型直接回答，不调用工具', () async {
    final client = FakeClient([
      const ChatReply(content: '本月共 ¥578.00，主要在食堂和火锅。'),
    ]);
    final answer = await askWith(client, '这个月花了多少');
    expect(answer.text, contains('578'));
    expect(answer.runs, isEmpty);
    expect(client.seen, hasLength(1));
    expect(client.seen.single.last.role, 'user');
  });

  test('一轮工具调用：执行后把结果回给模型', () async {
    final client = FakeClient([
      const ChatReply(
        toolCalls: [
          ToolCall(
            id: 'call_1',
            name: 'ledger_summary',
            argumentsJson: '{"range":"this_month"}',
          ),
        ],
      ),
      const ChatReply(content: '本月共 ¥578.00，日均 ¥144.50。'),
    ]);
    final answer = await askWith(client, '这个月花了多少');
    expect(answer.text, contains('578'));
    expect(answer.runs, hasLength(1));
    expect(answer.runs.single.name, 'ledger_summary');
    expect(answer.runs.single.result['total'], 578);

    expect(client.seen, hasLength(2));
    final second = client.seen[1];
    expect(second.map((m) => m.role).toList(), [
      'system',
      'user',
      'assistant',
      'tool',
    ]);
    expect(second.last.toolCallId, 'call_1');
    expect(second.last.content, contains('578'));
  });

  test('一轮多个工具都执行', () async {
    final client = FakeClient([
      const ChatReply(
        toolCalls: [
          ToolCall(
            id: 'c1',
            name: 'ledger_summary',
            argumentsJson: '{"range":"this_month"}',
          ),
          ToolCall(id: 'c2', name: 'budget_status', argumentsJson: '{}'),
        ],
      ),
      const ChatReply(content: '本月花了 ¥578，还剩 ¥622。'),
    ]);
    final answer = await askWith(client, '本月花了多少，还剩多少');
    expect(answer.runs, hasLength(2));
    expect(answer.runs.first.result['total'], 578);
    expect(answer.runs.last.result['month_remain'], 622);
    expect(client.seen[1].map((m) => m.role).toList(), [
      'system',
      'user',
      'assistant',
      'tool',
      'tool',
    ]);
  });

  test('未知工具作为错误交还给模型', () async {
    final client = FakeClient([
      const ChatReply(
        toolCalls: [
          ToolCall(id: 'c1', name: 'drop_table', argumentsJson: '{}'),
        ],
      ),
      const ChatReply(content: '账本里查不到这个。'),
    ]);
    final answer = await askWith(client, '把数据删了');
    expect(answer.runs.single.result['error'], contains('没有这个工具'));
  });

  test('非法 JSON 参数作为错误交还', () async {
    final client = FakeClient([
      const ChatReply(
        toolCalls: [
          ToolCall(
            id: 'c1',
            name: 'ledger_summary',
            argumentsJson: '{bad json',
          ),
        ],
      ),
      const ChatReply(content: '没查明白。'),
    ]);
    final answer = await askWith(client, '这个月');
    expect(answer.runs.single.result['error'], contains('不是合法 JSON'));
  });

  test('工具参数错误（非法范围）也回给模型', () async {
    final client = FakeClient([
      const ChatReply(
        toolCalls: [
          ToolCall(
            id: 'c1',
            name: 'ledger_summary',
            argumentsJson: '{"range":"this_year"}',
          ),
        ],
      ),
      const ChatReply(content: '这个范围还查不了。'),
    ]);
    final answer = await askWith(client, '今年花了多少');
    expect(answer.runs.single.result['error'], contains('range'));
  });

  test('add_entries 起草后随答案返回，但不落库', () async {
    final tools = fixedTools();
    final before = tools.app.entries.length;
    final client = FakeClient([
      const ChatReply(
        toolCalls: [
          ToolCall(
            id: 'c1',
            name: 'add_entries',
            argumentsJson:
                '{"entries":[{"name":"奶茶","amount":15,"date":"2026-12-04"}]}',
          ),
        ],
      ),
      const ChatReply(content: '已经准备好 1 笔，确认后才会记上。'),
    ]);

    final answer = await AskAgent(client: client).ask(
      question: '记一笔奶茶15',
      config: AiConfig.deepseek,
      apiKey: 'test-key',
      tools: tools,
    );

    expect(answer.text, contains('确认'));
    expect(answer.drafts, hasLength(1));
    expect(answer.drafts.single.name, '奶茶');
    expect(answer.drafts.single.amount, 15);
    expect(answer.runs.single.name, 'add_entries');
    expect(tools.app.entries, hasLength(before));
  });

  test('连续调用满 3 轮仍不回答就报错', () async {
    const call = ChatReply(
      toolCalls: [
        ToolCall(
          id: 'c1',
          name: 'ledger_summary',
          argumentsJson: '{"range":"this_month"}',
        ),
      ],
    );
    final client = FakeClient([call, call, call, call, call]);
    expect(() => askWith(client, '一直查'), throwsA(isA<AiException>()));
  });

  test('空问题直接拒绝', () {
    final client = FakeClient([]);
    expect(() => askWith(client, '   '), throwsA(isA<AiException>()));
  });
}

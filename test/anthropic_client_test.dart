import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/tools.dart';

http.Response jsonResponse(Map<String, dynamic> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('complete 走 Anthropic messages 协议', () async {
    late http.Request seen;
    final mock = MockClient((req) async {
      seen = req;
      return jsonResponse({
        'content': [
          {'type': 'text', 'text': '{"items":[]}'},
        ],
      });
    });

    final text = await AiClient(httpClient: mock).complete(
      config: AiConfig.anthropic,
      apiKey: 'k',
      system: 'sys',
      user: '记一笔',
    );

    expect(text, '{"items":[]}');
    expect(seen.url.toString(), 'https://api.anthropic.com/v1/messages');
    expect(seen.headers['x-api-key'], 'k');
    expect(seen.headers['anthropic-version'], '2023-06-01');
    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    expect(body['model'], 'claude-sonnet-5-5');
    expect(body['max_tokens'], 1024);
    expect(body['system'], 'sys');
    expect(body.containsKey('response_format'), isFalse);
    expect((body['messages'] as List).single['role'], 'user');
  });

  test('chat 解析 tool_use，并把工具定义换成 input_schema', () async {
    late http.Request seen;
    final mock = MockClient((req) async {
      seen = req;
      return jsonResponse({
        'content': [
          {'type': 'text', 'text': '我查一下'},
          {
            'type': 'tool_use',
            'id': 'toolu_1',
            'name': 'ledger_summary',
            'input': {'range': 'this_month'},
          },
        ],
      });
    });

    final reply = await AiClient(httpClient: mock).chat(
      config: AiConfig.anthropic,
      apiKey: 'k',
      messages: [ChatMessage.system('你是助手'), ChatMessage.user('这个月花了多少')],
      tools: LedgerTools.definitions,
    );

    expect(reply.content, '我查一下');
    expect(reply.toolCalls.single.id, 'toolu_1');
    expect(reply.toolCalls.single.name, 'ledger_summary');
    expect(jsonDecode(reply.toolCalls.single.argumentsJson), {
      'range': 'this_month',
    });

    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    expect(body['system'], '你是助手');
    expect(body['tool_choice'], {'type': 'auto'});
    final tools = body['tools'] as List<dynamic>;
    expect(tools, hasLength(5));
    final first = tools.first as Map<String, dynamic>;
    expect(first['name'], 'ledger_summary');
    expect(first['input_schema'], isA<Map<dynamic, dynamic>>());
    expect(first.containsKey('function'), isFalse);
    final messages = body['messages'] as List<dynamic>;
    expect(messages, hasLength(1));
    expect(
      ((messages.first as Map<String, dynamic>)['content'] as List<dynamic>)
          .first['type'],
      'text',
    );
  });

  test('多条工具结果合并进一条 user 消息', () async {
    late http.Request seen;
    final mock = MockClient((req) async {
      seen = req;
      return jsonResponse({
        'content': [
          {'type': 'text', 'text': '算好了'},
        ],
      });
    });

    await AiClient(httpClient: mock).chat(
      config: AiConfig.anthropic,
      apiKey: 'k',
      messages: const [
        ChatMessage.system('sys'),
        ChatMessage.user('q'),
        ChatMessage.assistant(
          toolCalls: [
            ToolCall(
              id: 'c1',
              name: 'ledger_summary',
              argumentsJson: '{"range":"this_month"}',
            ),
            ToolCall(id: 'c2', name: 'budget_status', argumentsJson: '{}'),
          ],
        ),
        ChatMessage.tool(toolCallId: 'c1', content: '{"total":1}'),
        ChatMessage.tool(toolCallId: 'c2', content: '{"remain":2}'),
      ],
    );

    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    final messages = body['messages'] as List;
    expect(messages.map((m) => m['role']).toList(), [
      'user',
      'assistant',
      'user',
    ]);
    final last = messages.last['content'] as List;
    expect(last, hasLength(2));
    expect(last.every((b) => b['type'] == 'tool_result'), isTrue);
    expect((messages[1]['content'] as List), hasLength(2));
  });

  test('跨源 303 不转发 x-api-key，也不转发账本请求体', () async {
    final seen = <http.Request>[];
    final mock = MockClient((req) async {
      seen.add(req);
      if (seen.length == 1) {
        return http.Response(
          '',
          303,
          headers: {'location': 'https://other.example/v1/messages'},
        );
      }
      return jsonResponse({
        'content': [
          {'type': 'text', 'text': '{"items":[]}'},
        ],
      });
    });

    final text = await AiClient(httpClient: mock).complete(
      config: AiConfig.anthropic,
      apiKey: 'test-secret',
      system: 'sys',
      user: '账本内容',
    );

    expect(text, '{"items":[]}');
    expect(seen, hasLength(2));
    expect(seen.first.headers['x-api-key'], 'test-secret');
    expect(seen.last.method, 'GET');
    expect(seen.last.body, isEmpty);
    expect(seen.last.headers['x-api-key'], isNull);
    expect(seen.last.headers['authorization'], isNull);
  });

  test('重定向从 HTTPS 降级到 HTTP 时拒绝发送下一跳', () async {
    var calls = 0;
    final mock = MockClient((req) async {
      calls++;
      return http.Response(
        '',
        303,
        headers: {'location': 'http://localhost/v1/messages'},
      );
    });

    await expectLater(
      () => AiClient(httpClient: mock).complete(
        config: AiConfig.anthropic,
        apiKey: 'test-secret',
        system: 'sys',
        user: '账本内容',
      ),
      throwsA(
        isA<AiException>().having((e) => e.message, 'message', contains('不安全')),
      ),
    );
    expect(calls, 1);
  });

  test('同源 307 保留 POST 请求体和鉴权头', () async {
    final seen = <http.Request>[];
    final mock = MockClient((req) async {
      seen.add(req);
      if (seen.length == 1) {
        return http.Response(
          '',
          307,
          headers: {'location': 'https://api.anthropic.com/v1/messages-retry'},
        );
      }
      return jsonResponse({
        'content': [
          {'type': 'text', 'text': '{"items":[]}'},
        ],
      });
    });

    final text = await AiClient(httpClient: mock).complete(
      config: AiConfig.anthropic,
      apiKey: 'test-secret',
      system: 'sys',
      user: '账本内容',
    );

    expect(text, '{"items":[]}');
    expect(seen, hasLength(2));
    expect(seen.last.method, 'POST');
    expect(seen.last.body, contains('账本内容'));
    expect(seen.last.headers['x-api-key'], 'test-secret');
  });

  test('跨源 307 在发送下一跳前拒绝', () async {
    var calls = 0;
    final mock = MockClient((_) async {
      calls++;
      return http.Response(
        '',
        307,
        headers: {'location': 'https://other.example/v1/messages'},
      );
    });

    await expectLater(
      () => AiClient(httpClient: mock).complete(
        config: AiConfig.anthropic,
        apiKey: 'test-secret',
        system: 'sys',
        user: '账本内容',
      ),
      throwsA(
        isA<AiException>().having((e) => e.message, 'message', contains('跨源')),
      ),
    );
    expect(calls, 1);
  });

  test('401 映射为 Key 无效', () async {
    final mock = MockClient((_) async => http.Response('{}', 401));
    expect(
      () => AiClient(httpClient: mock).chat(
        config: AiConfig.anthropic,
        apiKey: 'bad',
        messages: [ChatMessage.user('q')],
      ),
      throwsA(
        isA<AiException>().having(
          (e) => e.message,
          'message',
          contains('API Key'),
        ),
      ),
    );
  });
}

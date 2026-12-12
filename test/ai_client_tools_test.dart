import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/tools.dart';

http.Response jsonResponse(Object body, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  test('解析 tool_calls，并把工具定义发出去', () async {
    late Map<String, dynamic> sent;
    final mock = MockClient((req) async {
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      return jsonResponse({
        'choices': [
          {
            'message': {
              'role': 'assistant',
              'content': null,
              'tool_calls': [
                {
                  'id': 'call_1',
                  'type': 'function',
                  'function': {
                    'name': 'ledger_summary',
                    'arguments': '{"range":"this_month"}',
                  },
                },
              ],
            },
          },
        ],
      });
    });
    final client = AiClient(httpClient: mock);

    final reply = await client.chat(
      config: AiConfig.deepseek,
      apiKey: 'k',
      messages: [ChatMessage.system('s'), ChatMessage.user('这个月花了多少')],
      tools: LedgerTools.definitions,
    );

    expect(reply.content, isNull);
    expect(reply.toolCalls.single.id, 'call_1');
    expect(reply.toolCalls.single.name, 'ledger_summary');
    expect(reply.toolCalls.single.argumentsJson, '{"range":"this_month"}');
    expect(sent['tool_choice'], 'auto');
    expect(sent['tools'], isA<List<dynamic>>());
    expect(sent['tools'] as List<dynamic>, hasLength(5));
    expect(sent.containsKey('response_format'), isFalse);
  });

  test('纯文本回答也能解析', () async {
    final mock = MockClient(
      (_) async => jsonResponse({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': '本月花了 ¥578。'},
          },
        ],
      }),
    );
    final reply = await AiClient(httpClient: mock).chat(
      config: AiConfig.deepseek,
      apiKey: 'k',
      messages: [ChatMessage.user('这个月花了多少')],
      tools: LedgerTools.definitions,
    );
    expect(reply.content, '本月花了 ¥578。');
    expect(reply.toolCalls, isEmpty);
  });

  test('assistant 的 tool_calls 和 tool 结果按协议序列化', () async {
    final assistant = ChatMessage.assistant(
      toolCalls: const [
        ToolCall(id: 'c1', name: 'ledger_summary', argumentsJson: '{}'),
      ],
    );
    final a = assistant.toJson();
    expect(a['role'], 'assistant');
    expect(a['tool_calls'], isA<List<dynamic>>());
    final call =
        (a['tool_calls'] as List<dynamic>).single as Map<String, dynamic>;
    expect(call['id'], 'c1');
    expect(call['type'], 'function');
    expect(
      (call['function'] as Map<String, dynamic>)['name'],
      'ledger_summary',
    );

    final tool = ChatMessage.tool(toolCallId: 'c1', content: '{"total":1}');
    expect(tool.toJson(), {
      'role': 'tool',
      'tool_call_id': 'c1',
      'content': '{"total":1}',
    });
  });

  test('请求里带上 assistant 和 tool 消息', () async {
    late Map<String, dynamic> sent;
    final mock = MockClient((req) async {
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      return jsonResponse({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': '好'},
          },
        ],
      });
    });
    await AiClient(httpClient: mock).chat(
      config: AiConfig.deepseek,
      apiKey: 'k',
      messages: [
        ChatMessage.system('s'),
        ChatMessage.user('q'),
        ChatMessage.assistant(
          toolCalls: const [
            ToolCall(id: 'c1', name: 'budget_status', argumentsJson: '{}'),
          ],
        ),
        ChatMessage.tool(toolCallId: 'c1', content: '{"budget":1200}'),
      ],
      tools: LedgerTools.definitions,
    );
    final messages = sent['messages'] as List;
    expect(messages.map((m) => (m as Map)['role']).toList(), [
      'system',
      'user',
      'assistant',
      'tool',
    ]);
    expect((messages.last as Map)['tool_call_id'], 'c1');
  });

  test('arguments 是对象时转成字符串', () async {
    final mock = MockClient(
      (_) async => jsonResponse({
        'choices': [
          {
            'message': {
              'content': null,
              'tool_calls': [
                {
                  'id': 'c1',
                  'function': {
                    'name': 'ledger_summary',
                    'arguments': {'range': 'this_month'},
                  },
                },
              ],
            },
          },
        ],
      }),
    );
    final reply = await AiClient(httpClient: mock).chat(
      config: AiConfig.deepseek,
      apiKey: 'k',
      messages: [ChatMessage.user('q')],
    );
    expect(jsonDecode(reply.toolCalls.single.argumentsJson), {
      'range': 'this_month',
    });
  });

  test('跨源 303 不转发 Authorization', () async {
    final seen = <http.Request>[];
    final mock = MockClient((req) async {
      seen.add(req);
      if (seen.length == 1) {
        return http.Response(
          '',
          303,
          headers: {'location': 'https://other.example/v1/chat/completions'},
        );
      }
      return jsonResponse({
        'choices': [
          {
            'message': {'content': '好'},
          },
        ],
      });
    });

    final reply = await AiClient(httpClient: mock).chat(
      config: AiConfig.deepseek,
      apiKey: 'test-secret',
      messages: [ChatMessage.user('账本内容')],
    );

    expect(reply.content, '好');
    expect(seen, hasLength(2));
    expect(seen.first.headers['Authorization'], 'Bearer test-secret');
    expect(seen.last.method, 'GET');
    expect(seen.last.body, isEmpty);
    expect(seen.last.headers['Authorization'], isNull);
    expect(seen.last.headers['x-api-key'], isNull);
  });

  test('401 映射成 Key 无效', () async {
    final mock = MockClient((_) async => jsonResponse({'error': 'bad'}, 401));
    expect(
      () => AiClient(httpClient: mock).chat(
        config: AiConfig.deepseek,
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

  test('既没有文本也没有工具调用时拒绝', () async {
    final mock = MockClient(
      (_) async => jsonResponse({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': '  '},
          },
        ],
      }),
    );
    expect(
      () => AiClient(httpClient: mock).chat(
        config: AiConfig.deepseek,
        apiKey: 'k',
        messages: [ChatMessage.user('q')],
      ),
      throwsA(isA<AiException>()),
    );
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/ask_agent.dart';
import 'package:pocket_book/agent/tools.dart';
import 'package:pocket_book/app_state.dart';

void main() {
  test('起草记账的提示词和工具说明都要求返现冲减成净额', () async {
    Map<String, dynamic>? sent;
    final client = MockClient((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '好的'},
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final app = AppState(clock: () => DateTime(2026, 12, 4, 12));
    final agent = AskAgent(client: AiClient(httpClient: client));

    await agent.ask(
      question: '烤肉饭14元，返现5元',
      config: AiConfig.deepseek,
      apiKey: 'test-key',
      tools: LedgerTools(app),
    );

    final messages = (sent!['messages'] as List).cast<Map<String, dynamic>>();
    final system =
        messages.firstWhere((m) => m['role'] == 'system')['content'] as String;
    expect(system, contains('返现'));
    expect(system, contains('净支出'));
    expect(system, contains('烤肉饭'));

    final tools = (sent!['tools'] as List).cast<Map<String, dynamic>>();
    final add = tools.firstWhere(
      (t) => (t['function'] as Map)['name'] == 'add_entries',
    );
    final params = (add['function'] as Map)['parameters'] as Map;
    final entries = (params['properties'] as Map)['entries'] as Map;
    final items = entries['items'] as Map;
    final amount = (items['properties'] as Map)['amount'] as Map;
    expect(amount['description'], contains('净支出'));
  });
}

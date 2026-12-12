import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_config.dart';

class AiException implements Exception {
  final String message;
  const AiException(this.message);

  @override
  String toString() => message;
}

/// 一条对话消息：system / user / assistant / tool。
class ChatMessage {
  final String role;
  final String? content;
  final List<ToolCall> toolCalls;
  final String? toolCallId;

  const ChatMessage.system(this.content)
    : role = 'system',
      toolCalls = const [],
      toolCallId = null;

  const ChatMessage.user(this.content)
    : role = 'user',
      toolCalls = const [],
      toolCallId = null;

  const ChatMessage.assistant({this.content, this.toolCalls = const []})
    : role = 'assistant',
      toolCallId = null;

  const ChatMessage.tool({required this.toolCallId, this.content})
    : role = 'tool',
      toolCalls = const [];

  Map<String, dynamic> toJson() {
    if (role == 'assistant' && toolCalls.isNotEmpty) {
      return {
        'role': 'assistant',
        'content': content ?? '',
        'tool_calls': [for (final c in toolCalls) c.toJson()],
      };
    }
    if (role == 'tool') {
      return {
        'role': 'tool',
        'tool_call_id': toolCallId,
        'content': content ?? '',
      };
    }
    return {'role': role, 'content': content ?? ''};
  }
}

class ToolCall {
  final String id;
  final String name;
  final String argumentsJson;

  const ToolCall({
    required this.id,
    required this.name,
    required this.argumentsJson,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': 'function',
    'function': {'name': name, 'arguments': argumentsJson},
  };
}

class ChatReply {
  final String? content;
  final List<ToolCall> toolCalls;

  const ChatReply({this.content, this.toolCalls = const []});
}

/// 最小化的模型客户端：OpenAI 兼容协议（chat/completions）和
/// Anthropic 原生协议（v1/messages），都支持工具调用，带超时。
class AiClient {
  final http.Client _http;

  AiClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  /// 单轮、只要文本，用于输入解析。
  Future<String> complete({
    required AiConfig config,
    required String apiKey,
    required String system,
    required String user,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (config.isAnthropic) {
      final data = await _request(
        config,
        apiKey,
        {
          'model': config.model,
          'max_tokens': 1024,
          'temperature': 0,
          'system': system,
          'messages': [
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': user},
              ],
            },
          ],
        },
        timeout,
        uri: config.messagesUri,
        headers: _anthropicHeaders(apiKey),
      );
      final text = _anthropicText(data);
      if (text.isEmpty) throw const AiException('服务没有返回内容');
      return text;
    }

    final message = await _request(
      config,
      apiKey,
      {
        'model': config.model,
        'temperature': 0,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': user},
        ],
        'response_format': {'type': 'json_object'},
      },
      timeout,
      retryWithoutJsonMode: {
        'model': config.model,
        'temperature': 0,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': user},
        ],
      },
    );
    final messageMap = _openAiMessage(data: message);
    final content = messageMap['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const AiException('服务没有返回内容');
    }
    return content;
  }

  /// 一轮对话，可能带回 tool_calls，由调用方执行工具后再发下一轮。
  Future<ChatReply> chat({
    required AiConfig config,
    required String apiKey,
    required List<ChatMessage> messages,
    List<Map<String, dynamic>>? tools,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (config.isAnthropic) {
      return _chatAnthropic(
        config: config,
        apiKey: apiKey,
        messages: messages,
        tools: tools,
        timeout: timeout,
      );
    }
    return _chatOpenAi(
      config: config,
      apiKey: apiKey,
      messages: messages,
      tools: tools,
      timeout: timeout,
    );
  }

  Future<ChatReply> _chatOpenAi({
    required AiConfig config,
    required String apiKey,
    required List<ChatMessage> messages,
    List<Map<String, dynamic>>? tools,
    required Duration timeout,
  }) async {
    final hasTools = tools != null && tools.isNotEmpty;
    final data = await _request(config, apiKey, {
      'model': config.model,
      'temperature': 0,
      'messages': [for (final m in messages) m.toJson()],
      if (hasTools) 'tools': tools,
      if (hasTools) 'tool_choice': 'auto',
    }, timeout);
    final message = _openAiMessage(data: data);

    final content = message['content'];
    final calls = <ToolCall>[];
    final rawCalls = message['tool_calls'];
    if (rawCalls is List) {
      for (var i = 0; i < rawCalls.length; i++) {
        final raw = rawCalls[i];
        if (raw is! Map) continue;
        final fn = raw['function'];
        if (fn is! Map) continue;
        final name = fn['name'];
        if (name is! String || name.isEmpty) continue;
        final id = raw['id'];
        final args = fn['arguments'];
        calls.add(
          ToolCall(
            id: id is String && id.isNotEmpty ? id : 'call_$i',
            name: name,
            argumentsJson: args is String ? args : jsonEncode(args ?? const {}),
          ),
        );
      }
    }

    final text = content is String ? content : null;
    if ((text == null || text.trim().isEmpty) && calls.isEmpty) {
      throw const AiException('服务没有返回内容');
    }
    return ChatReply(content: text, toolCalls: calls);
  }

  Future<ChatReply> _chatAnthropic({
    required AiConfig config,
    required String apiKey,
    required List<ChatMessage> messages,
    List<Map<String, dynamic>>? tools,
    required Duration timeout,
  }) async {
    final hasTools = tools != null && tools.isNotEmpty;
    final system = messages
        .where((m) => m.role == 'system')
        .map((m) => m.content ?? '')
        .where((s) => s.isNotEmpty)
        .join('\n\n');
    final data = await _request(
      config,
      apiKey,
      {
        'model': config.model,
        'max_tokens': 1024,
        'temperature': 0,
        if (system.isNotEmpty) 'system': system,
        'messages': _anthropicMessages(messages),
        if (hasTools)
          'tools': [
            for (final t in tools)
              if (t['function'] is Map)
                {
                  'name': (t['function'] as Map)['name'],
                  'description': (t['function'] as Map)['description'],
                  'input_schema':
                      (t['function'] as Map)['parameters'] ??
                      {'type': 'object', 'properties': {}},
                },
          ],
        if (hasTools) 'tool_choice': {'type': 'auto'},
      },
      timeout,
      uri: config.messagesUri,
      headers: _anthropicHeaders(apiKey),
    );

    final blocks = data['content'];
    final texts = <String>[];
    final calls = <ToolCall>[];
    if (blocks is List) {
      for (var i = 0; i < blocks.length; i++) {
        final block = blocks[i];
        if (block is! Map) continue;
        if (block['type'] == 'text' && block['text'] is String) {
          final t = (block['text'] as String).trim();
          if (t.isNotEmpty) texts.add(t);
        } else if (block['type'] == 'tool_use') {
          final name = block['name'];
          if (name is! String || name.isEmpty) continue;
          final id = block['id'];
          calls.add(
            ToolCall(
              id: id is String && id.isNotEmpty ? id : 'call_$i',
              name: name,
              argumentsJson: jsonEncode(block['input'] ?? const {}),
            ),
          );
        }
      }
    }

    final text = texts.isEmpty ? null : texts.join('\n');
    if (text == null && calls.isEmpty) {
      throw const AiException('服务没有返回内容');
    }
    return ChatReply(content: text, toolCalls: calls);
  }

  /// OpenAI 消息转 Anthropic：system 抽出，tool 结果合并进一条 user 消息。
  List<Map<String, dynamic>> _anthropicMessages(List<ChatMessage> messages) {
    final out = <Map<String, dynamic>>[];
    var toolResultsOpen = false;
    for (final m in messages) {
      if (m.role == 'system') continue;

      if (m.role == 'tool') {
        final block = {
          'type': 'tool_result',
          'tool_use_id': m.toolCallId,
          'content': m.content ?? '',
        };
        if (toolResultsOpen && out.isNotEmpty) {
          (out.last['content'] as List).add(block);
        } else {
          out.add({
            'role': 'user',
            'content': [block],
          });
          toolResultsOpen = true;
        }
        continue;
      }

      toolResultsOpen = false;
      if (m.role == 'assistant') {
        final blocks = <Map<String, dynamic>>[];
        final text = m.content;
        if (text != null && text.trim().isNotEmpty) {
          blocks.add({'type': 'text', 'text': text});
        }
        for (final c in m.toolCalls) {
          Object? input;
          try {
            input = jsonDecode(
              c.argumentsJson.trim().isEmpty ? '{}' : c.argumentsJson,
            );
          } catch (_) {
            input = const <String, dynamic>{};
          }
          blocks.add({
            'type': 'tool_use',
            'id': c.id,
            'name': c.name,
            'input': input is Map ? input : const <String, dynamic>{},
          });
        }
        out.add({'role': 'assistant', 'content': blocks});
        continue;
      }

      out.add({
        'role': 'user',
        'content': [
          if ((m.content ?? '').isNotEmpty) {'type': 'text', 'text': m.content},
        ],
      });
    }
    return out;
  }

  Map<String, String> _anthropicHeaders(String apiKey) => {
    'x-api-key': apiKey,
    'anthropic-version': '2023-06-01',
    'content-type': 'application/json',
  };

  String _anthropicText(Map<String, dynamic> data) {
    final blocks = data['content'];
    if (blocks is! List) return '';
    return [
      for (final b in blocks)
        if (b is Map && b['type'] == 'text' && b['text'] is String)
          b['text'] as String,
    ].join('\n').trim();
  }

  Map<String, dynamic> _openAiMessage({required Map<String, dynamic> data}) {
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiException('服务没有返回内容');
    }
    final first = choices.first;
    final message = first is Map ? first['message'] : null;
    if (message is! Map) {
      throw const AiException('服务没有返回内容');
    }
    return message.cast<String, dynamic>();
  }

  /// 发请求、映射状态、解析 JSON。给了 [retryWithoutJsonMode] 时，
  /// 400 会去掉 response_format 再试一次，兼容不认它的接口。
  Future<Map<String, dynamic>> _request(
    AiConfig config,
    String apiKey,
    Map<String, dynamic> body,
    Duration timeout, {
    Uri? uri,
    Map<String, String>? headers,
    Map<String, dynamic>? retryWithoutJsonMode,
  }) async {
    final endpointError = AiConfig.validateBaseUrl(config.baseUrl);
    if (endpointError != null) throw AiException(endpointError);

    http.Response res;
    try {
      res = await _post(
        uri ?? config.chatUri,
        headers ??
            {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
        body,
      ).timeout(timeout);
      if (retryWithoutJsonMode != null && res.statusCode == 400) {
        res = await _post(
          uri ?? config.chatUri,
          headers ??
              {
                'Authorization': 'Bearer $apiKey',
                'Content-Type': 'application/json',
              },
          retryWithoutJsonMode,
        ).timeout(timeout);
      }
    } on TimeoutException {
      throw const AiException('请求超时，请检查网络');
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiException('网络请求失败');
    }

    if (res.statusCode != 200) {
      final message = switch (res.statusCode) {
        401 || 403 => 'API Key 无效或无权限',
        429 => '请求太频繁，稍后再试',
        >= 500 => '服务暂时不可用',
        _ => '服务返回 ${res.statusCode}',
      };
      throw AiException(message);
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
    } catch (_) {
      throw const AiException('服务返回的内容无法解析');
    }
    if (decoded is! Map) throw const AiException('服务返回的内容格式不对');
    return decoded.cast<String, dynamic>();
  }

  Future<http.Response> _post(
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic> body,
  ) async {
    var current = uri;
    var currentHeaders = Map<String, String>.of(headers);
    var method = 'POST';
    String? payload = jsonEncode(body);

    for (var redirects = 0; ; redirects++) {
      final request = http.Request(method, current)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers.addAll(currentHeaders);
      if (payload != null) request.body = payload;
      final streamed = await _http.send(request);
      final response = await http.Response.fromStream(streamed);
      if (!_redirectStatuses.contains(response.statusCode)) return response;

      if (redirects >= 4) throw const AiException('服务重定向次数过多');
      final location = response.headers['location'];
      if (location == null || location.trim().isEmpty) return response;

      final Uri next;
      try {
        next = current.resolve(location.trim()).replace(fragment: '');
      } on FormatException {
        throw const AiException('服务重定向地址无效');
      }
      if (current.scheme == 'https' && next.scheme != 'https') {
        throw const AiException('拒绝不安全的 HTTPS 降级重定向');
      }
      final validationTarget = Uri(
        scheme: next.scheme,
        userInfo: next.userInfo,
        host: next.host,
        port: next.hasPort ? next.port : null,
        path: next.path,
      );
      if (AiConfig.validateBaseUrl(validationTarget.toString()) != null) {
        throw const AiException('服务重定向地址不被允许');
      }

      final sameOrigin = _sameOrigin(current, next);
      final preservesBody =
          response.statusCode == 307 || response.statusCode == 308;
      if (!sameOrigin && preservesBody) {
        throw const AiException('拒绝不安全的跨源请求体重定向');
      }
      if (!sameOrigin) {
        // Dart 默认只保护 Authorization 等标准头，x-api-key 必须显式移除。
        currentHeaders.removeWhere(
          (key, _) =>
              key.toLowerCase() == 'authorization' ||
              key.toLowerCase() == 'x-api-key',
        );
      }
      if (response.statusCode == 301 ||
          response.statusCode == 302 ||
          response.statusCode == 303) {
        method = 'GET';
        payload = null;
        currentHeaders.removeWhere(
          (key, _) =>
              key.toLowerCase() == 'content-type' ||
              key.toLowerCase() == 'content-length',
        );
      }
      current = next;
    }
  }

  static const _redirectStatuses = {301, 302, 303, 307, 308};

  bool _sameOrigin(Uri a, Uri b) {
    int port(Uri uri) {
      if (uri.hasPort) return uri.port;
      return uri.scheme == 'https' ? 443 : 80;
    }

    return a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
        a.host.toLowerCase() == b.host.toLowerCase() &&
        port(a) == port(b);
  }
}

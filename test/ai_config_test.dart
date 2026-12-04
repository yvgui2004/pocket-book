import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';

void main() {
  group('AiConfig.validateBaseUrl', () {
    test('接受 HTTPS', () {
      expect(AiConfig.validateBaseUrl('https://api.deepseek.com/v1'), isNull);
      expect(AiConfig.validateBaseUrl('https://api.anthropic.com'), isNull);
    });

    test('接受本机和局域网 HTTP', () {
      for (final url in [
        'http://localhost:8080/v1',
        'http://127.0.0.1:1234/v1',
        'http://10.0.0.2:8000',
        'http://172.16.0.1',
        'http://172.31.255.254',
        'http://192.168.1.5:8080/v1',
        'http://169.254.1.2',
        'http://[::1]:8080/v1',
      ]) {
        expect(AiConfig.validateBaseUrl(url), isNull, reason: url);
      }
    });

    test('拒绝公网明文 HTTP', () {
      expect(
        AiConfig.validateBaseUrl('http://example.com/v1'),
        contains('HTTPS'),
      );
      expect(AiConfig.validateBaseUrl('http://172.32.0.1'), contains('HTTPS'));
      expect(AiConfig.validateBaseUrl('http://192.169.0.1'), contains('HTTPS'));
    });

    test('拒绝错误协议、空地址和带账号密码的地址', () {
      expect(AiConfig.validateBaseUrl(''), contains('不能为空'));
      expect(AiConfig.validateBaseUrl('api.example.com'), isNotNull);
      expect(AiConfig.validateBaseUrl('ftp://example.com'), contains('https'));
      expect(
        AiConfig.validateBaseUrl('https://user:pass@example.com'),
        contains('账号密码'),
      );
    });

    test('拒绝查询参数和片段', () {
      expect(
        AiConfig.validateBaseUrl('https://example.com/v1?key=1'),
        contains('查询参数'),
      );
      expect(
        AiConfig.validateBaseUrl('https://example.com/v1#x'),
        contains('查询参数'),
      );
    });

    test('去掉末尾斜杠', () {
      const config = AiConfig(baseUrl: 'https://example.com/v1///');
      expect(config.normalizedBaseUrl, 'https://example.com/v1');
      expect(
        config.chatUri.toString(),
        'https://example.com/v1/chat/completions',
      );
    });

    test('Anthropic 地址不重复拼 /v1', () {
      const config = AiConfig(
        provider: 'anthropic',
        baseUrl: 'https://api.anthropic.com/v1',
      );
      expect(
        config.messagesUri.toString(),
        'https://api.anthropic.com/v1/messages',
      );
    });
  });

  group('AiClient 接口地址兜底', () {
    test('公网 HTTP 在发请求前就失败', () async {
      final client = AiClient();
      await expectLater(
        client.complete(
          config: const AiConfig(baseUrl: 'http://example.com/v1'),
          apiKey: 'test-key',
          system: 'system',
          user: 'user',
        ),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('HTTPS'),
          ),
        ),
      );
    });
  });
}

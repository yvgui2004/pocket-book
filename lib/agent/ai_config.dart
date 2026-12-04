/// AI 解析所需的接口配置。兼容 OpenAI chat/completions 协议。
class AiConfig {
  final String provider; // deepseek | bailian | custom
  final String baseUrl;
  final String model;

  const AiConfig({
    this.provider = 'deepseek',
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.model = 'deepseek-chat',
  });

  static const deepseek = AiConfig(
    provider: 'deepseek',
    baseUrl: 'https://api.deepseek.com/v1',
    model: 'deepseek-chat',
  );

  static const bailian = AiConfig(
    provider: 'bailian',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    model: 'qwen-plus',
  );

  static const anthropic = AiConfig(
    provider: 'anthropic',
    baseUrl: 'https://api.anthropic.com',
    model: 'claude-sonnet-5-5',
  );

  static String labelOf(String provider) => switch (provider) {
    'deepseek' => 'DeepSeek',
    'bailian' => '百炼（通义）',
    'anthropic' => 'Anthropic',
    _ => '自定义',
  };

  bool get isAnthropic => provider == 'anthropic';

  /// 校验接口地址。返回 null 表示可用，否则返回给用户看的错误。
  ///
  /// 只允许 HTTPS；本机/局域网地址可以用 HTTP，方便连本地网关。
  static String? validateBaseUrl(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return '接口地址不能为空';
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) {
      return '接口地址要填完整，例如 https://api.deepseek.com/v1';
    }
    if (uri.userInfo.isNotEmpty) return '接口地址不要带账号密码，Key 单独填';
    if (uri.hasQuery || uri.hasFragment) {
      return '接口地址不要带查询参数或 # 片段';
    }
    if (uri.scheme == 'https') return null;
    if (uri.scheme == 'http') {
      return _isLocalHost(uri.host) ? null : '接口地址必须用 HTTPS；只有本机或局域网地址可以用 HTTP';
    }
    return '接口地址必须以 https:// 开头';
  }

  /// 请求前再做一次兜底，避免旧配置或绕过界面时把 Key 明文发出去。
  bool get isEndpointAllowed => validateBaseUrl(baseUrl) == null;

  static bool _isLocalHost(String host) {
    final h = host.toLowerCase().replaceAll(RegExp(r'\.$'), '');
    if (h == 'localhost' || h == '::1' || h == '0.0.0.0') return true;
    final parts = h.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null || n < 0 || n > 255) return false;
      octets.add(n);
    }
    // 127.0.0.0/8、10.0.0.0/8、192.168.0.0/16、172.16.0.0/12、169.254.0.0/16
    if (octets[0] == 127 || octets[0] == 10) return true;
    if (octets[0] == 192 && octets[1] == 168) return true;
    if (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) return true;
    if (octets[0] == 169 && octets[1] == 254) return true;
    return false;
  }

  /// 去掉末尾斜杠，避免拼出 `//chat/completions`。
  String get normalizedBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Uri get chatUri => Uri.parse('$normalizedBaseUrl/chat/completions');

  /// Anthropic 原生协议：`{base}/v1/messages`，base 已经带 /v1 时不再重复。
  Uri get messagesUri {
    final base = normalizedBaseUrl;
    return Uri.parse(
      base.endsWith('/v1') ? '$base/messages' : '$base/v1/messages',
    );
  }
}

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

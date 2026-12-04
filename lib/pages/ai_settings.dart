import 'package:material_ui/material_ui.dart';

import '../agent/ai_client.dart';
import '../agent/ai_config.dart';
import '../agent/key_store.dart';
import '../app_state.dart';
import '../theme.dart';

/// 设置页里的「AI 理解」分组。独立成块，避免把设置页改成有状态组件。
class AiSettingsSection extends StatefulWidget {
  final AppState app;
  final KeyStore? keyStore;

  const AiSettingsSection({super.key, required this.app, this.keyStore});

  @override
  State<AiSettingsSection> createState() => _AiSettingsSectionState();
}

class _AiSettingsSectionState extends State<AiSettingsSection> {
  KeyStore? _ownKeyStore;
  KeyStore get _keys => widget.keyStore ?? (_ownKeyStore ??= SecureKeyStore());

  bool? _keySet;
  bool _testing = false;

  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    _refreshKey();
  }

  Future<void> _refreshKey() async {
    final key = await _keys.read();
    if (mounted) setState(() => _keySet = key != null);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _group(c, [
          _row(
            c,
            'AI 理解',
            trailing: Switch.adaptive(
              value: app.aiEnabled,
              activeThumbColor: c.accent,
              onChanged: (v) => app.setAiEnabled(v),
            ),
          ),
          if (app.aiEnabled) ...[
            _row(
              c,
              '服务商',
              trailing: _trailingText(c, AiConfig.labelOf(app.aiProvider)),
              onTap: _pickProvider,
            ),
            _row(
              c,
              '接口地址',
              sub: true,
              trailing: _trailingText(c, app.aiBaseUrl, maxWidth: 210),
              onTap: () => _editText(
                title: '接口地址',
                initial: app.aiBaseUrl,
                hint: 'https://api.deepseek.com/v1',
                validate: AiConfig.validateBaseUrl,
                onSave: (v) => app.setAiConfig(baseUrl: v),
              ),
            ),
            _row(
              c,
              '模型',
              sub: true,
              trailing: _trailingText(c, app.aiModel),
              onTap: () => _editText(
                title: '模型',
                initial: app.aiModel,
                hint: 'deepseek-chat',
                onSave: (v) => app.setAiConfig(model: v),
              ),
            ),
            _row(
              c,
              'API Key',
              sub: true,
              trailing: _trailingText(
                c,
                _keySet == null ? '…' : (_keySet! ? '已设置' : '未设置'),
              ),
              onTap: _editKey,
            ),
            _row(
              c,
              '测试连接',
              sub: true,
              trailing: _testing
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: c.accent,
                      ),
                    )
                  : Icon(Icons.chevron_right_rounded, size: 16, color: c.sub),
              onTap: _testing ? null : _test,
            ),
          ],
        ]),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '开启后，模型理解会把当前这句话发给你配置的服务商；问账本会发问题、当天日期和本次查到的数字。整本账和历史记录不会上传。关闭时完全走本地规则。',
            style: TextStyle(fontSize: 11, color: c.sub, height: 1.6),
          ),
        ),
      ],
    );
  }

  Widget _group(AppColors c, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _row(
    AppColors c,
    String label, {
    required Widget trailing,
    VoidCallback? onTap,
    bool sub = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: EdgeInsets.only(left: sub ? 28 : 14, right: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line, width: 0.6)),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: sub ? 12 : 13,
                color: sub ? c.sub : c.text,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: trailing,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _trailingText(AppColors c, String text, {double maxWidth = 160}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              color: c.sub,
              fontFeatures: tabularFigures,
            ),
          ),
        ),
        Icon(Icons.chevron_right_rounded, size: 16, color: c.sub),
      ],
    );
  }

  Future<void> _pickProvider() async {
    final provider = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        Widget item(String key, String label, String hint) {
          return ListTile(
            title: Text(label, style: TextStyle(fontSize: 14, color: c.text)),
            subtitle: Text(hint, style: TextStyle(fontSize: 11, color: c.sub)),
            trailing: widget.app.aiProvider == key
                ? Icon(Icons.check_rounded, size: 18, color: c.accent)
                : null,
            onTap: () => Navigator.pop(ctx, key),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              item('deepseek', 'DeepSeek', 'https://api.deepseek.com/v1'),
              item(
                'bailian',
                '百炼（通义）',
                'https://dashscope.aliyuncs.com/compatible-mode/v1',
              ),
              item('anthropic', 'Anthropic', 'https://api.anthropic.com（原生协议）'),
              item('custom', '自定义', '自己填接口地址和模型名'),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (provider == null) return;
    switch (provider) {
      case 'deepseek':
        await app.setAiConfig(
          provider: 'deepseek',
          baseUrl: AiConfig.deepseek.baseUrl,
          model: AiConfig.deepseek.model,
        );
        break;
      case 'bailian':
        await app.setAiConfig(
          provider: 'bailian',
          baseUrl: AiConfig.bailian.baseUrl,
          model: AiConfig.bailian.model,
        );
        break;
      case 'anthropic':
        await app.setAiConfig(
          provider: 'anthropic',
          baseUrl: AiConfig.anthropic.baseUrl,
          model: AiConfig.anthropic.model,
        );
        break;
      case 'custom':
        await app.setAiConfig(provider: 'custom');
        break;
    }
  }

  Future<void> _editText({
    required String title,
    required String initial,
    required String hint,
    required Future<void> Function(String value) onSave,
    String? Function(String value)? validate,
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(title, style: const TextStyle(fontSize: 15)),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: hint, errorText: error),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  final v = controller.text.trim();
                  if (v.isEmpty) {
                    setDialogState(() => error = '不能为空');
                    return;
                  }
                  final message = validate?.call(v);
                  if (message != null) {
                    setDialogState(() => error = message);
                    return;
                  }
                  Navigator.pop(ctx, v);
                },
                child: const Text('保存'),
              ),
            ],
          ),
        );
      },
    );
    if (value != null) await onSave(value);
  }

  Future<void> _editKey() async {
    final controller = TextEditingController();
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('API Key', style: TextStyle(fontSize: 15)),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(
            hintText: _keySet == true ? '已设置，留空不修改' : '粘贴 API Key',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          if (_keySet == true)
            TextButton(
              onPressed: () => Navigator.pop(ctx, '__clear__'),
              child: const Text('清除'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (action == null) return;
    if (action == '__clear__') {
      await _keys.write(null);
    } else if (action.isNotEmpty) {
      await _keys.write(action);
    }
    await _refreshKey();
  }

  Future<void> _test() async {
    final key = await _keys.read();
    if (key == null) {
      _snack('先填 API Key');
      return;
    }
    setState(() => _testing = true);
    try {
      final client = AiClient();
      await client.complete(
        config: app.aiConfig,
        apiKey: key,
        system: '只回复 ok',
        user: 'ping',
        timeout: const Duration(seconds: 10),
      );
      _snack('连接成功');
    } catch (e) {
      _snack('连接失败：$e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(milliseconds: 2200),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../amount.dart';
import '../export.dart';
import '../import.dart';
import '../theme.dart';
import 'ai_settings.dart';

const _appInfoChannel = MethodChannel('pocket_book/export');
const _githubUrl = 'https://github.com/yvgui2004';
const _githubLabel = 'github.com/yvgui2004';
const _privacyUrl =
    'https://github.com/yvgui2004/pocket-book/blob/main/PRIVACY.md';
const _email = '1493442405@qq.com';

class _AppVersionText extends StatefulWidget {
  const _AppVersionText();

  @override
  State<_AppVersionText> createState() => _AppVersionTextState();
}

class _AppVersionTextState extends State<_AppVersionText> {
  late final Future<String> _version = _readVersion();

  Future<String> _readVersion() async {
    try {
      final value = await _appInfoChannel.invokeMethod<String>(
        'getVersionName',
      );
      if (value != null && value.isNotEmpty) return value;
    } on MissingPluginException {
      // 单元测试和非 Android 宿主没有这个通道。
    } on PlatformException {
      // 读取失败时显示未知，不退回一个可能过期的硬编码版本。
    }
    return '未知';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return FutureBuilder<String>(
      future: _version,
      initialData: '…',
      builder: (context, snapshot) => Text(
        '版本 ${snapshot.data}',
        style: TextStyle(fontSize: 13, color: c.sub),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  final AppState app;

  /// 测试时替换导出实现；正常运行时走系统另存为。
  final Future<ExportStatus> Function()? exportLedger;

  /// 测试时替换导入实现；正常运行时走系统文件选择器。
  final Future<ImportedLedger?> Function()? importLedger;

  const SettingsPage({
    super.key,
    required this.app,
    this.exportLedger,
    this.importLedger,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            return ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                24 + bottomSafeInset(context),
              ),
              children: [
                _header(context, c),
                const SizedBox(height: 10),
                _group(c, [
                  _row(
                    c,
                    '每月预算',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '¥${_trim(app.budget)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: c.sub,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: c.sub,
                        ),
                      ],
                    ),
                    onTap: () => _editBudget(context),
                  ),
                  _row(
                    c,
                    '字体大小',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _fontName(app.fontScale),
                          style: TextStyle(fontSize: 13, color: c.sub),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: c.sub,
                        ),
                      ],
                    ),
                    onTap: () => _cycleFont(app),
                  ),
                ]),
                const SizedBox(height: 12),
                _group(c, [
                  _themeRow(c, '跟随系统', 'system'),
                  _themeRow(c, '自动按时间', 'auto'),
                  if (app.themeMode == 'auto')
                    _row(
                      c,
                      '日间时段',
                      sub: true,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${_hh(app.dayStartHour)}:00 — ${_hh(app.nightStartHour)}:00',
                            style: TextStyle(
                              fontSize: 13,
                              color: c.sub,
                              fontFeatures: tabularFigures,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: c.sub,
                          ),
                        ],
                      ),
                      onTap: () => _editDayNight(context),
                    ),
                  _themeRow(c, '浅色', 'light'),
                  _themeRow(c, '深色', 'dark'),
                ]),
                const SizedBox(height: 12),
                AiSettingsSection(app: app),
                const SizedBox(height: 12),
                _group(c, [
                  _row(
                    c,
                    '导出账本',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'SQLite',
                          style: TextStyle(
                            fontSize: 13,
                            color: c.sub,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: c.sub,
                        ),
                      ],
                    ),
                    onTap: () => _export(context),
                  ),
                  _row(
                    c,
                    '导入账本',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '合并 / 覆盖',
                          style: TextStyle(fontSize: 13, color: c.sub),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: c.sub,
                        ),
                      ],
                    ),
                    onTap: () => _import(context),
                  ),
                ]),
                const SizedBox(height: 12),
                _group(c, [
                  _row(c, '关于', trailing: const _AppVersionText()),
                  _row(
                    c,
                    'GitHub',
                    trailing: Text(
                      _githubLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13,
                        color: c.sub,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                    onTap: () =>
                        _openUrl(context, _githubUrl, _githubUrl, 'GitHub 链接'),
                  ),
                  _row(
                    c,
                    '隐私说明',
                    trailing: Text(
                      'PRIVACY.md',
                      style: TextStyle(
                        fontSize: 13,
                        color: c.sub,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                    onTap: () =>
                        _openUrl(context, _privacyUrl, _privacyUrl, '隐私说明'),
                  ),
                  _row(
                    c,
                    '邮箱',
                    trailing: Text(
                      _email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13,
                        color: c.sub,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                    onTap: () =>
                        _openUrl(context, 'mailto:$_email', _email, '邮箱'),
                  ),
                ]),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '热力按每月预算的 1/30 作为每日基准：绿色低于一半，黄色接近日预算，橙色超出，红色严重超支。\n'
                    '自动模式下按设定的日间时段切换浅色和深色。\n'
                    '导出的账本是 SQLite 快照，不含 API Key，桌面 MCP 服务可以直接读它。',
                    style: TextStyle(fontSize: 11, color: c.sub, height: 1.6),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppColors c) {
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.chevron_left_rounded, size: 24, color: c.sub),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
          const SizedBox(width: 4),
          Text(
            '设置',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.text,
            ),
          ),
        ],
      ),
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
        height: 48,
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

  Widget _themeRow(AppColors c, String label, String mode) {
    return _row(
      c,
      label,
      onTap: () => app.setThemeMode(mode),
      trailing: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: app.themeMode == mode ? c.accent : c.line,
            width: 1.5,
          ),
        ),
        child: app.themeMode == mode
            ? Center(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.accent,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  String _fontName(double v) {
    if (v <= 0.95) return '小';
    if (v <= 1.05) return '标准';
    if (v <= 1.2) return '大';
    return '特大';
  }

  Future<void> _export(BuildContext context) async {
    final status = await (exportLedger ?? LedgerExport.exportDatabase)();
    if (!context.mounted) return;
    final message = switch (status) {
      ExportStatus.saved => '已导出，桌面 MCP 可以读这个文件',
      ExportStatus.cancelled => '已取消导出',
      ExportStatus.unsupported => '这台设备不支持导出',
      ExportStatus.failed => '导出失败，请再试一次',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _import(BuildContext context) async {
    ImportedLedger? imported;
    try {
      imported = await (importLedger ?? LedgerImport.pickAndRead)();
    } on FormatException catch (e) {
      if (context.mounted) _toast(context, '导入失败：${e.message}');
      return;
    } on MissingPluginException {
      if (context.mounted) _toast(context, '这台设备不支持导入');
      return;
    } catch (_) {
      if (context.mounted) {
        _toast(context, '导入失败，请确认选的是账本导出的文件');
      }
      return;
    }
    if (!context.mounted) return;
    if (imported == null) {
      _toast(context, '已取消导入');
      return;
    }

    final first = imported.firstDate;
    final last = imported.lastDate;
    final range = first == null || last == null
        ? '没有记录'
        : '${_dateText(first)} — ${_dateText(last)}';
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '导入 ${imported!.entries.length} 笔',
          style: const TextStyle(fontSize: 15),
        ),
        content: Text(
          '$range\n\n'
          '合并：保留现有 ${app.entries.length} 笔，跳过同名、同金额、同日期、同来源的重复。\n'
          '覆盖：清空现有 ${app.entries.length} 笔，换成本次导入'
          '${imported.budget != null ? '，预算更新为 ¥${_trim(imported.budget!)}' : ''}。',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'merge'),
            child: const Text('合并'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'replace'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('覆盖'),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;

    try {
      if (choice == 'merge') {
        final r = await app.mergeEntries(imported.entries);
        final skipped = r.skipped > 0 ? '，跳过 ${r.skipped} 笔重复' : '';
        if (context.mounted) _toast(context, '已合并 ${r.added} 笔$skipped');
      } else {
        await app.replaceEntries(imported.entries, budget: imported.budget);
        if (context.mounted) {
          _toast(context, '已导入 ${imported.entries.length} 笔，原记录已清空');
        }
      }
    } catch (_) {
      if (context.mounted) _toast(context, '导入失败，请再试一次');
    }
  }

  String _dateText(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _openUrl(
    BuildContext context,
    String url,
    String copy,
    String what,
  ) async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      ok = false;
    }
    if (ok || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: copy));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('打不开$what，已复制到剪贴板'),
        duration: const Duration(milliseconds: 1800),
      ),
    );
  }

  void _cycleFont(AppState app) {
    const next = [1.0, 1.15, 1.3, 0.9];
    final i = next.indexWhere((v) => (v - app.fontScale).abs() < 0.01);
    app.setFontScale(next[(i + 1) % next.length]);
  }

  Future<void> _editBudget(BuildContext context) async {
    final controller = TextEditingController(
      text: app.budget.toStringAsFixed(0),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('每月预算', style: TextStyle(fontSize: 15)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(prefixText: '¥ '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final v = parseAmount(controller.text);
              Navigator.pop(ctx, v);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (value != null) app.setBudget(value);
  }

  Future<void> _editDayNight(BuildContext context) async {
    final start = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: app.dayStartHour, minute: 0),
      helpText: '日间开始',
    );
    if (start == null || !context.mounted) return;
    final end = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: app.nightStartHour, minute: 0),
      helpText: '夜间开始',
    );
    if (end == null) return;
    await app.setDayNight(start.hour, end.hour);
  }

  String _hh(int h) => h.toString().padLeft(2, '0');

  String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

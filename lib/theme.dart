import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 底部系统栏需要的安全间距。
///
/// Android 全面屏手势下，部分机型不把底部手势条算进 MediaQuery.padding，
/// 导致 SafeArea 让不出位置，底部控件被系统手势条压住。这里取
/// padding / viewPadding / systemGestureInsets 三者的最大值兜底。
/// 调用方需要把 SafeArea 的 bottom 关掉，自己用这个值做底部内边距。
double bottomSafeInset(BuildContext context) {
  final mq = MediaQuery.of(context);
  if (mq.viewInsets.bottom > 0) return mq.padding.bottom; // 键盘弹起时由 Scaffold 处理
  return math.max(
    mq.padding.bottom,
    math.max(mq.viewPadding.bottom, mq.systemGestureInsets.bottom),
  );
}

class AppColors {
  final Color bg;
  final Color surface;
  final Color text;
  final Color sub;
  final Color line;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color warn;
  final Color warnSoft;
  final bool isDark;

  const AppColors({
    required this.bg,
    required this.surface,
    required this.text,
    required this.sub,
    required this.line,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.warn,
    required this.warnSoft,
    required this.isDark,
  });

  static const light = AppColors(
    bg: Color(0xFFF7F4EC),
    surface: Color(0xFFFFFDF7),
    text: Color(0xFF1F1D18),
    sub: Color(0xFF6E695E),
    line: Color(0xFFDDD5C5),
    accent: Color(0xFF2F4FBF),
    accentStrong: Color(0xFF2F4FBF),
    accentSoft: Color(0xFFEAEDF8),
    warn: Color(0xFFB3261E),
    warnSoft: Color(0xFFF7E9E6),
    isDark: false,
  );

  static const dark = AppColors(
    bg: Color(0xFF0F1115),
    surface: Color(0xFF181B20),
    text: Color(0xFFE6E8EB),
    sub: Color(0xFF8B9199),
    line: Color(0xFF262A31),
    accent: Color(0xFF6B85FF),
    accentStrong: Color(0xFF85A0FF),
    accentSoft: Color(0xFF1B2340),
    warn: Color(0xFFFF6369),
    warnSoft: Color(0xFF3A1F22),
    isDark: true,
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// 系统字号 × App 内字号，并限制在 0.8–1.6。
///
/// 之前直接用 App 的 fontScale 覆盖 textScaler，会忽略 Android 的字体大小设置；
/// 这里以 14sp 正文为基准合并两者，极端字号也不至于把首屏撑坏。
TextScaler appTextScaler(BuildContext context, double fontScale) {
  final system = MediaQuery.textScalerOf(context);
  final base = system.scale(14) / 14;
  final factor = (base * fontScale).clamp(0.8, 1.6);
  return TextScaler.linear(factor);
}

ThemeData buildAppTheme(AppColors c) {
  final brightness = c.isDark ? Brightness.dark : Brightness.light;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: c.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: brightness,
      surface: c.surface,
    ).copyWith(primary: c.accent, error: c.warn),
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.accent),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.isDark
          ? const Color(0xFF2A2D33)
          : const Color(0xFF202329),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 12),
    ),
  );
}

/// 数字用等宽字形，列表里上下对齐不跳动。
const tabularFigures = <FontFeature>[FontFeature.tabularFigures()];

/// 账本页的衬线数字。Android 的 `serif` 会落到 Noto Serif，
/// 不额外打包字体，也能和正文的无衬线保持对比。
const ledgerSerif = 'serif';

String money(double v) => '${v < 0 ? '-' : ''}¥${v.abs().toStringAsFixed(2)}';

String weekdayName(DateTime d) =>
    const ['一', '二', '三', '四', '五', '六', '日'][d.weekday - 1];

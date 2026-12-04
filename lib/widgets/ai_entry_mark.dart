import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../route_observer.dart';
import '../theme.dart';

/// 首页右上角的「问账本」入口。
///
/// 一笔画的灰线气泡 + 右上角账本红 AI：
/// - 进入首页、从其他页面回来、App 回到前台，整体入场各播一次；
/// - 落定后 AI 两个字母同步呼吸，一直循环；
/// - 系统关闭动画时直接落到静止终态。
class AiEntryMark extends StatefulWidget {
  final AppColors colors;
  final VoidCallback onTap;

  const AiEntryMark({super.key, required this.colors, required this.onTap});

  @override
  State<AiEntryMark> createState() => _AiEntryMarkState();
}

class _AiEntryMarkState extends State<AiEntryMark>
    with TickerProviderStateMixin, RouteAware, WidgetsBindingObserver {
  static const _introDuration = Duration(milliseconds: 1440);
  static const _breathDuration = Duration(milliseconds: 3000);

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: _introDuration,
  );
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: _breathDuration,
  );

  PageRoute<dynamic>? _route;
  bool _reduceMotion = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final changed = reduce != _reduceMotion;
    _reduceMotion = reduce;
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _route) {
      if (_route != null) appRouteObserver.unsubscribe(this);
      _route = route;
      appRouteObserver.subscribe(this, route);
    }
    if (!_started) {
      _started = true;
      _play();
    } else if (changed) {
      _play();
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _intro.dispose();
    _breath.dispose();
    super.dispose();
  }

  /// 入场只播一遍；播完接上常驻呼吸。
  void _play() {
    if (_reduceMotion) {
      _breath.stop();
      _breath.value = 0;
      _intro.value = 1;
      return;
    }
    _breath.stop();
    _breath.value = 0;
    _intro.value = 0;
    _intro.forward().whenComplete(() {
      if (mounted && !_reduceMotion) _breath.repeat();
    });
  }

  @override
  void didPopNext() => _play();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _play();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: widget.onTap,
      tooltip: '问账本',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
      ),
      icon: SizedBox(
        width: 24,
        height: 24,
        child: AnimatedBuilder(
          animation: Listenable.merge([_intro, _breath]),
          builder: (context, _) {
            final intro = _intro.value;
            final draw = _segment(
              intro,
              120 / 1440,
              680 / 1440,
              const Cubic(0.22, 0.78, 0.2, 1),
            );
            final popA = _segment(
              intro,
              620 / 1440,
              1000 / 1440,
              const Cubic(0.18, 1.26, 0.36, 1),
            );
            final popI = _segment(
              intro,
              730 / 1440,
              1110 / 1440,
              const Cubic(0.18, 1.26, 0.36, 1),
            );
            final nudge = _nudgeAt(
              _segment(intro, 1020 / 1440, 1, Curves.linear),
            );
            // 呼吸：两个字母同一拍，暗到两成再亮回来。
            final wave = 0.5 - 0.5 * math.cos(2 * math.pi * _breath.value);
            final breathAlpha = 1 - 0.76 * wave;
            final breathScale = 1 - 0.06 * wave;

            return CustomPaint(
              painter: _AiMarkPainter(
                sub: widget.colors.sub,
                red: widget.colors.warn,
                draw: draw,
                popA: _popIn(popA),
                popI: _popIn(popI),
                popScaleA: _popScale(popA),
                popScaleI: _popScale(popI),
                nudge: nudge,
                breathAlpha: breathAlpha,
                breathScale: breathScale,
              ),
            );
          },
        ),
      ),
    );
  }

  /// 把 0..1 的控制器值映射到某个时间段，并套上曲线；段外分别取 0 和 1。
  static double _segment(double t, double begin, double end, Curve curve) {
    if (t <= begin) return 0;
    if (t >= end) return 1;
    return curve.transform((t - begin) / (end - begin));
  }

  /// 落字：先到 0.84 缩一下再弹到 1.035，最后回到 1。
  static double _popScale(double raw) {
    // 落字曲线带过冲，参数可能略大于 1；先夹到 0..1 再用。
    final p = raw.clamp(0.0, 1.0);
    if (p <= 0) return 0.84;
    if (p < 0.62) {
      return 0.84 + (1.035 - 0.84) * Curves.easeOut.transform(p / 0.62);
    }
    return 1.035 - 0.035 * Curves.easeInOut.transform((p - 0.62) / 0.38);
  }

  static double _popIn(double p) => p <= 0 ? 0 : (p / 0.34).clamp(0.0, 1.0);

  /// 入场最后轻顶一下：38% 到 1.105，再回 1。
  static double _nudgeAt(double t) {
    if (t <= 0) return 1;
    if (t < 0.38) return 1 + 0.105 * Curves.easeOut.transform(t / 0.38);
    return 1 + 0.105 * (1 - Curves.easeInOut.transform((t - 0.38) / 0.62));
  }
}

class _AiMarkPainter extends CustomPainter {
  final Color sub;
  final Color red;
  final double draw;
  final double popA;
  final double popI;
  final double popScaleA;
  final double popScaleI;
  final double nudge;
  final double breathAlpha;
  final double breathScale;

  _AiMarkPainter({
    required this.sub,
    required this.red,
    required this.draw,
    required this.popA,
    required this.popI,
    required this.popScaleA,
    required this.popScaleI,
    required this.nudge,
    required this.breathAlpha,
    required this.breathScale,
  });

  static final Path _bubble = Path()
    ..moveTo(10.6, 5.75)
    ..lineTo(7.4, 5.75)
    ..arcToPoint(
      const Offset(4.4, 8.75),
      radius: const Radius.circular(3),
      clockwise: false,
    )
    ..lineTo(4.4, 12.4)
    ..arcToPoint(
      const Offset(7.4, 15.4),
      radius: const Radius.circular(3),
      clockwise: false,
    )
    ..lineTo(8.8, 15.4)
    ..lineTo(6.9, 18.275)
    ..lineTo(11.8, 15.4)
    ..lineTo(15.7, 15.4)
    ..arcToPoint(
      const Offset(18.7, 12.4),
      radius: const Radius.circular(3),
      clockwise: false,
    )
    ..lineTo(18.7, 9.9);

  static final Path _a = Path()
    ..moveTo(11.2, 9.3)
    ..lineTo(13.7, 3.0)
    ..lineTo(16.2, 9.3);
  static final Path _aBar = Path()
    ..moveTo(12.35, 6.75)
    ..lineTo(15.05, 6.75);
  static final Path _iStem = Path()
    ..moveTo(18.7, 3.0)
    ..lineTo(18.7, 9.3);
  static final Path _iTop = Path()
    ..moveTo(17.55, 3.0)
    ..lineTo(19.85, 3.0);
  static final Path _iBottom = Path()
    ..moveTo(17.55, 9.3)
    ..lineTo(19.85, 9.3);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.save();
    canvas.scale(scale);

    // 整体轻顶。
    canvas.translate(12, 12);
    canvas.scale(nudge);
    canvas.translate(-12, -12);

    final bubblePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = sub;

    if (draw <= 0) {
      // nothing yet
    } else if (draw >= 1) {
      canvas.drawPath(_bubble, bubblePaint);
    } else {
      final metric = _bubble.computeMetrics().first;
      canvas.drawPath(metric.extractPath(0, metric.length * draw), bubblePaint);
    }

    _letter(
      canvas,
      [(_a, 1.3), (_aBar, 1.15)],
      anchor: const Offset(13.7, 9.95),
      pop: popA,
      popScale: popScaleA,
    );
    _letter(
      canvas,
      [(_iStem, 1.3), (_iTop, 1.15), (_iBottom, 1.15)],
      anchor: const Offset(18.7, 9.88),
      pop: popI,
      popScale: popScaleI,
    );

    canvas.restore();
  }

  void _letter(
    Canvas canvas,
    List<(Path, double)> paths, {
    required Offset anchor,
    required double pop,
    required double popScale,
  }) {
    if (pop <= 0) return;
    final alpha = (red.a * pop * breathAlpha).clamp(0.0, 1.0);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = red.withValues(alpha: alpha);

    canvas.save();
    canvas.translate(0, 1.2 * (1 - pop));
    canvas.translate(anchor.dx, anchor.dy);
    canvas.scale(popScale * breathScale);
    canvas.translate(-anchor.dx, -anchor.dy);
    for (final (path, width) in paths) {
      paint.strokeWidth = width;
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AiMarkPainter old) {
    return old.sub != sub ||
        old.red != red ||
        old.draw != draw ||
        old.popA != popA ||
        old.popI != popI ||
        old.popScaleA != popScaleA ||
        old.popScaleI != popScaleI ||
        old.nudge != nudge ||
        old.breathAlpha != breathAlpha ||
        old.breathScale != breathScale;
  }
}

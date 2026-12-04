import 'package:material_ui/material_ui.dart';

/// 落账动效的统一节奏：0.5× 演示速度，即 480ms 的两倍。
const Duration kLedgerMotionDuration = Duration(milliseconds: 960);

/// 金额从当前显示值补间到新值，不回到 0 重来。
///
/// [T] 必须是值类型（实现 `==`），否则每次重建都会重新起一段动画。
/// 首帧直接显示目标值，不播动画；系统关闭动画时直接跳到终值。
class AnimatedLedgerValue<T> extends StatefulWidget {
  final T value;
  final T Function(T from, T to, double t) lerp;
  final Widget Function(BuildContext context, T value) builder;
  final Duration duration;
  final Curve curve;

  const AnimatedLedgerValue({
    super.key,
    required this.value,
    required this.lerp,
    required this.builder,
    this.duration = kLedgerMotionDuration,
    this.curve = Curves.easeOutCubic,
  });

  @override
  State<AnimatedLedgerValue<T>> createState() => _AnimatedLedgerValueState<T>();
}

class _AnimatedLedgerValueState<T> extends State<AnimatedLedgerValue<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late T _from;
  late T _to;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _from = _to = widget.value;
    _controller.value = 1;
  }

  @override
  void didUpdateWidget(covariant AnimatedLedgerValue<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) {
      _controller.duration = widget.duration;
    }
    if (widget.value == oldWidget.value) return;

    // 从当前显示值接着走；动画中途改目标也不会跳回去。
    _from = _sample();
    _to = widget.value;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  T _sample() {
    if (_controller.value >= 1) return _to;
    final t = widget.curve.transform(_controller.value).clamp(0.0, 1.0);
    return widget.lerp(_from, _to, t);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(context, _sample()),
    );
  }
}

/// 今日页大数字一行：余额、今日已花、额度、百分比同一条时间线。
@immutable
class HeroLedgerValues {
  final double todayLeft;
  final double todayTotal;
  final double allowance;
  final double? usedPct;

  const HeroLedgerValues({
    required this.todayLeft,
    required this.todayTotal,
    required this.allowance,
    required this.usedPct,
  });

  static HeroLedgerValues lerp(
    HeroLedgerValues a,
    HeroLedgerValues b,
    double t,
  ) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    double mix(double x, double y) => x + (y - x) * t;
    return HeroLedgerValues(
      todayLeft: mix(a.todayLeft, b.todayLeft),
      todayTotal: mix(a.todayTotal, b.todayTotal),
      allowance: mix(a.allowance, b.allowance),
      usedPct: a.usedPct == null || b.usedPct == null
          ? b.usedPct
          : mix(a.usedPct!, b.usedPct!),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is HeroLedgerValues &&
      other.todayLeft == todayLeft &&
      other.todayTotal == todayTotal &&
      other.allowance == allowance &&
      other.usedPct == usedPct;

  @override
  int get hashCode => Object.hash(todayLeft, todayTotal, allowance, usedPct);
}

/// 本月 / 本周一行：余额、进度条、已花、每日可用、日均一起走。
@immutable
class BudgetLedgerValues {
  final double remain;
  final double spent;
  final double pct;
  final double daily;
  final double avg;

  const BudgetLedgerValues({
    required this.remain,
    required this.spent,
    required this.pct,
    required this.daily,
    required this.avg,
  });

  static BudgetLedgerValues lerp(
    BudgetLedgerValues a,
    BudgetLedgerValues b,
    double t,
  ) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    double mix(double x, double y) => x + (y - x) * t;
    return BudgetLedgerValues(
      remain: mix(a.remain, b.remain),
      spent: mix(a.spent, b.spent),
      pct: mix(a.pct, b.pct),
      daily: mix(a.daily, b.daily),
      avg: mix(a.avg, b.avg),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BudgetLedgerValues &&
      other.remain == remain &&
      other.spent == spent &&
      other.pct == pct &&
      other.daily == daily &&
      other.avg == avg;

  @override
  int get hashCode => Object.hash(remain, spent, pct, daily, avg);
}

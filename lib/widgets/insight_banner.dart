import 'package:flutter/material.dart';

import '../insights.dart';
import '../theme.dart';

/// 今日页上的一条观察：默认只露最要紧的一条，点开看全部，可当天关闭。
class InsightBanner extends StatelessWidget {
  final List<Insight> insights;
  final VoidCallback onDismiss;

  const InsightBanner({
    super.key,
    required this.insights,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final top = insights.first;
    final warn = top.level == InsightLevel.warn;
    final fg = warn ? c.warn : c.accent;
    final bg = warn ? c.warnSoft : c.accentSoft;

    return Material(
      key: const ValueKey('insight-banner'),
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openSheet(context, c),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 2, 7),
          child: Row(
            children: [
              Icon(
                warn ? Icons.trending_up : Icons.insights,
                size: 15,
                color: fg,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      top.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      top.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: fg.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 15,
                color: fg.withValues(alpha: 0.55),
              ),
              Semantics(
                button: true,
                label: '今天不再显示观察',
                child: InkWell(
                  key: const ValueKey('insight-dismiss'),
                  borderRadius: BorderRadius.circular(17),
                  onTap: onDismiss,
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: fg.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSheet(BuildContext context, AppColors c) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '本月观察',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                    ),
                  ),
                  const Spacer(),
                  Text('本地计算', style: TextStyle(fontSize: 11, color: c.sub)),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '只根据账本里的记录估算，不联网。',
                style: TextStyle(fontSize: 11, color: c.sub),
              ),
              const SizedBox(height: 14),
              for (final ins in insights) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        ins.level == InsightLevel.warn
                            ? Icons.trending_up
                            : Icons.insights,
                        size: 15,
                        color: ins.level == InsightLevel.warn
                            ? c.warn
                            : c.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ins.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ins.detail,
                            style: TextStyle(
                              fontSize: 11,
                              color: c.sub,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('知道了'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

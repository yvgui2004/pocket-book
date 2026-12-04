import 'package:material_ui/material_ui.dart';

import '../insights.dart';
import '../theme.dart';

/// 今日页的常驻观察：只露最要紧的一条，不提供关闭或展开操作。
class InsightBanner extends StatelessWidget {
  final List<Insight> insights;

  /// 没有结论时的文案，由今日页按数据量决定。
  final String emptyTitle;
  final String emptyDetail;

  const InsightBanner({
    super.key,
    required this.insights,
    this.emptyTitle = '本月开销平稳',
    this.emptyDetail = '暂无需要提醒的变化 · 本地计算',
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final top = insights.isEmpty ? null : insights.first;
    final warn = top?.level == InsightLevel.warn;
    final title = top?.title ?? emptyTitle;
    final detail = top?.detail ?? emptyDetail;

    return Padding(
      key: const ValueKey('insight-banner'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: warn ? c.warn : c.text,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: c.sub, height: 1.35),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../amount.dart';
import '../models.dart';
import '../theme.dart';

/// AI 解析/起草结果的确认卡。确认前不落库，单条可改可删。
class DraftConfirmCard extends StatelessWidget {
  final List<DraftEntry> drafts;
  final String title;
  final bool busy;
  final ValueChanged<int> onEdit;
  final ValueChanged<int> onDelete;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const DraftConfirmCard({
    super.key,
    required this.drafts,
    this.title = 'AI 理解为',
    this.busy = false,
    required this.onEdit,
    required this.onDelete,
    required this.onCancel,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 14, color: c.accent),
              const SizedBox(width: 5),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.accent,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: busy ? null : onCancel,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: c.sub),
                ),
              ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < drafts.length; i++)
                    _row(context, c, i, drafts[i]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              TextButton(
                onPressed: busy ? null : onCancel,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text('取消', style: TextStyle(fontSize: 12, color: c.sub)),
              ),
              const Spacer(),
              FilledButton(
                onPressed: busy ? null : onConfirm,
                style: FilledButton.styleFrom(
                  backgroundColor: c.accentStrong,
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy) ...[
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      '记上 ${drafts.length} 笔',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, AppColors c, int index, DraftEntry d) {
    return InkWell(
      onTap: busy ? null : () => onEdit(index),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.text),
                  ),
                  if (d.note != null)
                    Text(
                      d.note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: c.sub),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              money(d.amount),
              style: TextStyle(
                fontSize: 13,
                color: c.text,
                fontFeatures: tabularFigures,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '${d.date.month}月${d.date.day}日',
                style: TextStyle(
                  fontSize: 10,
                  color: c.accent,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              onTap: busy ? null : () => onDelete(index),
              borderRadius: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  Icons.remove_circle_outline,
                  size: 15,
                  color: c.sub,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 单条草稿的编辑弹窗。
class DraftEditDialog extends StatefulWidget {
  final DraftEntry draft;

  const DraftEditDialog({super.key, required this.draft});

  static Future<DraftEntry?> show(BuildContext context, DraftEntry draft) {
    return showDialog<DraftEntry>(
      context: context,
      builder: (_) => DraftEditDialog(draft: draft),
    );
  }

  @override
  State<DraftEditDialog> createState() => _DraftEditDialogState();
}

class _DraftEditDialogState extends State<DraftEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.draft.name,
  );
  late final TextEditingController _amount = TextEditingController(
    text: _trim(widget.draft.amount),
  );
  late DateTime _date = widget.draft.date;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = today.subtract(const Duration(days: 365));
    var initial = _date;
    if (initial.isAfter(today)) initial = today;
    if (initial.isBefore(first)) initial = first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: today,
      helpText: '选择日期',
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      widget.draft.copyWith(
        name: _name.text.trim(),
        amount: parseAmount(_amount.text)!,
        date: _date,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('修改这一笔', style: TextStyle(fontSize: 15)),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: '名称'),
              validator: (v) => (v == null || v.trim().isEmpty) ? '写个名称' : null,
            ),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: '金额',
                prefixText: '¥ ',
              ),
              validator: (v) {
                final a = parseAmount(v ?? '');
                if (a == null) return '金额需大于 0、不超过 1000000 且精确到分';
                return null;
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDate,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Text(
                      '日期',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_date.year}年${_date.month}月${_date.day}日 周${weekdayName(_date)}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.primary,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }

  String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

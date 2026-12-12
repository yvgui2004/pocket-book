import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../agent/ai_client.dart';
import '../agent/ask_agent.dart';
import '../agent/key_store.dart';
import '../agent/tools.dart';
import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/draft_confirm_card.dart';
import 'settings_page.dart';

/// 问账本：AI 先查账，也能起草记账；草稿经用户确认后才落库。
class AskPage extends StatefulWidget {
  final AppState app;
  final KeyStore? keyStore;
  final AskAgent? agent;

  const AskPage({super.key, required this.app, this.keyStore, this.agent});

  @override
  State<AskPage> createState() => _AskPageState();
}

class _AskPageState extends State<AskPage> {
  final _input = TextEditingController();
  late final KeyStore _keys = widget.keyStore ?? SecureKeyStore();

  bool _busy = false;
  bool _committing = false;
  bool _undoing = false;
  String? _error;
  AskAnswer? _answer;
  List<DraftEntry> _drafts = [];
  List<Entry> _committed = [];
  String? _lastAsked;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _input.removeListener(_onInputChanged);
    _input.dispose();
    super.dispose();
  }

  void _onInputChanged() => setState(() {});

  Future<void> _ask([String? preset]) async {
    if (_busy) return;
    final question = (preset ?? _input.text).trim();
    if (question.isEmpty) return;
    if (preset != null) {
      _input.text = preset;
      _input.selection = TextSelection.collapsed(offset: preset.length);
    }
    if (!widget.app.aiEnabled) {
      setState(() => _error = '先在设置里打开「AI 理解」');
      return;
    }

    final key = await _keys.read();
    if (!mounted) return;
    if (key == null) {
      setState(() => _error = '还没有填写 API Key，去设置 → AI 理解里填一下');
      return;
    }

    final seq = ++_seq;
    setState(() {
      _busy = true;
      _error = null;
      _answer = null;
      _drafts = [];
      _committed = [];
      _lastAsked = question;
    });
    FocusScope.of(context).unfocus();

    try {
      final answer = await (widget.agent ?? AskAgent()).ask(
        question: question,
        config: widget.app.aiConfig,
        apiKey: key,
        tools: LedgerTools(widget.app),
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        _answer = answer;
        _drafts = List.of(answer.drafts);
        _busy = false;
      });
      await widget.app.addAskRecord(
        AskRecord(
          question: question,
          answer: answer.text,
          tools: answer.runs.map((r) => r.name).toSet().toList(),
          at: DateTime.now(),
        ),
      );
    } on AiException catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = '查询失败，稍后再试';
        _busy = false;
      });
    }
  }

  Future<void> _editDraft(int index) async {
    if (_committing || index < 0 || index >= _drafts.length) return;
    final updated = await DraftEditDialog.show(context, _drafts[index]);
    if (updated != null && mounted && !_committing && index < _drafts.length) {
      setState(() => _drafts[index] = updated);
    }
  }

  void _deleteDraft(int index) {
    if (_committing || index < 0 || index >= _drafts.length) return;
    setState(() => _drafts.removeAt(index));
  }

  void _cancelDrafts() {
    // Once confirmed, the snapshot is already being written; hiding the card here
    // would tell the user it was cancelled while the entries still land.
    if (_committing) return;
    setState(() => _drafts = []);
  }

  Future<void> _commitDrafts() async {
    if (_drafts.isEmpty || _committing) return;
    final drafts = List.of(_drafts);
    setState(() => _committing = true);
    try {
      final added = await widget.app.addDrafts(drafts);
      if (!mounted) return;
      setState(() {
        _drafts = [];
        _committed = added;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '记账失败，请再试一次');
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  Future<void> _undoCommit() async {
    if (_undoing) return;
    final added = List.of(_committed);
    if (added.isEmpty) return;
    setState(() => _undoing = true);
    final ids = added.map((e) => e.id).whereType<int>().toList();
    try {
      await widget.app.deleteEntries(ids);
      if (!mounted) return;
      setState(() => _committed = []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已撤销 ${added.length} 笔'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '撤销失败，请到首页左滑删除');
    } finally {
      if (mounted) setState(() => _undoing = false);
    }
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SettingsPage(app: widget.app)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 6 + bottomSafeInset(context)),
          child: ListenableBuilder(
            listenable: widget.app,
            builder: (context, _) => Column(
              children: [
                _header(c),
                Expanded(
                  child: widget.app.aiEnabled ? _askBody(c) : _disabledBody(c),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AppColors c) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.chevron_left_rounded, size: 24, color: c.sub),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
          const SizedBox(width: 6),
          Text(
            '问账本',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '需确认',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: c.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _askBody(AppColors c) {
    return ListView(
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.auto_awesome, size: 13, color: c.accent),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'AI 可以查账，也能起草记账；草稿要你确认后才落库。'
                '问题和你查到的数字会发给所选服务商，整本账不会上传。',
                style: TextStyle(fontSize: 11, color: c.sub, height: 1.4),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _inputCard(c),
        const SizedBox(height: 10),
        _suggestions(c),
        if (_busy) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: c.accent,
                ),
              ),
              const SizedBox(width: 8),
              Text('正在思考…', style: TextStyle(fontSize: 12, color: c.sub)),
            ],
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          _errorCard(c, _error!),
        ],
        if (_answer != null) ...[
          const SizedBox(height: 14),
          _answerCard(c, _answer!),
          if (_drafts.isNotEmpty) ...[
            const SizedBox(height: 6),
            DraftConfirmCard(
              drafts: _drafts,
              title: 'AI 起草',
              busy: _committing,
              onEdit: _editDraft,
              onDelete: _deleteDraft,
              onCancel: _cancelDrafts,
              onConfirm: _commitDrafts,
            ),
          ],
          if (_committed.isNotEmpty) ...[
            const SizedBox(height: 6),
            _committedCard(c),
          ],
          const SizedBox(height: 8),
          Text(
            '回答由模型生成，数字来自本机账本。',
            style: TextStyle(fontSize: 10, color: c.sub),
          ),
        ],
        _history(c),
      ],
    );
  }

  List<AskRecord> get _visibleHistory {
    final items = widget.app.askHistory;
    if (_answer == null || _lastAsked == null) return items.take(5).toList();
    return items
        .where((r) => !(r.question == _lastAsked && r.answer == _answer!.text))
        .take(5)
        .toList();
  }

  Widget _history(AppColors c) {
    final items = _visibleHistory;
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        Row(
          children: [
            Text(
              '最近问过',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.sub,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: _busy ? null : widget.app.clearAskHistory,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 26),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: Text('清空', style: TextStyle(fontSize: 11, color: c.sub)),
            ),
          ],
        ),
        for (final r in items) _historyRow(c, r),
      ],
    );
  }

  Widget _historyRow(AppColors c, AskRecord r) {
    final at = r.at;
    final time =
        '${at.month}月${at.day}日 '
        '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: _busy ? null : () => _ask(r.question),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.question,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(time, style: TextStyle(fontSize: 10, color: c.sub)),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              r.answer,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: c.sub, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputCard(AppColors c) {
    final canSend = !_busy && _input.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          TextField(
            controller: _input,
            enabled: !_busy,
            minLines: 1,
            maxLines: 4,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            style: TextStyle(fontSize: 14, color: c.text, height: 1.45),
            decoration: InputDecoration(
              hintText: '这个月吃饭花了多少？',
              hintStyle: TextStyle(fontSize: 14, color: c.sub),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '${_input.text.characters.length}/200',
                style: TextStyle(fontSize: 10, color: c.sub),
              ),
              const SizedBox(width: 10),
              IconButton.filled(
                onPressed: canSend ? _ask : null,
                tooltip: '查一下',
                icon: const Icon(Icons.check_rounded, size: 18),
                style: IconButton.styleFrom(
                  minimumSize: const Size(40, 32),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _suggestions(AppColors c) {
    const items = ['这个月花了多少', '本周还剩多少', '这个月花得最多的是什么', '记一笔 20 元奶茶'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final q in items)
          ActionChip(
            label: Text(q),
            onPressed: _busy ? null : () => _ask(q),
            labelStyle: TextStyle(fontSize: 11, color: c.sub),
            backgroundColor: c.surface,
            side: BorderSide(color: c.line),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  Widget _errorCard(AppColors c, String message) {
    final configIssue =
        message.contains('API Key') || message.contains('AI 理解');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: c.warnSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: TextStyle(fontSize: 12, color: c.warn, height: 1.4),
          ),
          if (configIssue) ...[
            const SizedBox(height: 4),
            GestureDetector(
              onTap: _openSettings,
              child: Text(
                '去设置 →',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.warn,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _answerCard(AppColors c, AskAnswer answer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            answer.text,
            style: TextStyle(fontSize: 14, color: c.text, height: 1.5),
          ),
          if (answer.runs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: c.line),
            const SizedBox(height: 8),
            Text(
              '查了 ${answer.runs.length} 次 · '
              '${answer.runs.map((r) => _toolLabel(r.name)).toSet().join(' / ')}',
              style: TextStyle(fontSize: 10, color: c.sub),
            ),
          ],
        ],
      ),
    );
  }

  String _toolLabel(String name) => switch (name) {
    'ledger_summary' => '汇总',
    'ledger_search' => '明细',
    'ledger_top_names' => '排行',
    'budget_status' => '额度',
    'add_entries' => '起草',
    _ => '查询',
  };

  Widget _committedCard(AppColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline, size: 15, color: c.accent),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '已记上 ${_committed.length} 笔，首页已经能看到。',
              style: TextStyle(fontSize: 12, color: c.accent, height: 1.4),
            ),
          ),
          TextButton(
            onPressed: _undoCommit,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text('撤销', style: TextStyle(color: c.accent)),
          ),
        ],
      ),
    );
  }

  Widget _disabledBody(AppColors c) {
    return ListView(
      padding: const EdgeInsets.only(top: 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.auto_awesome, size: 22, color: c.accent),
              const SizedBox(height: 10),
              Text(
                'AI 理解还没打开',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '问账本需要先在设置里打开 AI 理解，并填好接口和 API Key。'
                '账本数据仍然只存在本机。',
                style: TextStyle(fontSize: 12, color: c.sub, height: 1.5),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _openSettings,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(96, 36),
                  textStyle: const TextStyle(fontSize: 13),
                ),
                child: const Text('去设置'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import '../app_state.dart';
import '../models.dart';

/// 工具参数不合法时抛出，上层会把它作为错误结果交还给模型。
class ToolException implements Exception {
  final String message;
  const ToolException(this.message);

  @override
  String toString() => message;
}

/// 账本的只读工具集。聚合在 Dart 里算完再交给模型，
/// 模型只负责选时间范围、关键词和读数，不接触整本账。
/// 唯一的写相关工具 `add_entries` 也只生成草稿，确认后才由界面落库。
class LedgerTools {
  static const ranges = [
    'today',
    'this_week',
    'this_month',
    'last_month',
    'last_7_days',
  ];

  static const _rangeDesc =
      'today=今天；this_week=本周（每月 1/8/15/22/29 日起的 7 天段）；'
      'this_month=本月；last_month=上个月；last_7_days=最近 7 天（含今天）';

  final AppState app;

  /// `add_entries` 生成的待确认草稿；只在本轮问答内有效。
  List<DraftEntry> pending = [];

  LedgerTools(this.app);

  static List<Map<String, dynamic>> get definitions => [
    {
      'type': 'function',
      'function': {
        'name': 'ledger_summary',
        'description':
            '统计一个时间范围内的支出总额、笔数、天数和日均。'
            '回答“花了多少”“日均多少”先用它。',
        'parameters': {
          'type': 'object',
          'properties': {
            'range': {
              'type': 'string',
              'enum': ranges,
              'description': _rangeDesc,
            },
          },
          'required': ['range'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'ledger_search',
        'description':
            '按名称关键词查明细，返回总金额和最多 20 条记录。'
            '用户问某一类或某一样东西时用它，关键词用账本里的叫法。',
        'parameters': {
          'type': 'object',
          'properties': {
            'range': {
              'type': 'string',
              'enum': ranges,
              'description': _rangeDesc,
            },
            'keyword': {
              'type': 'string',
              'description': '名称关键词，例如“奶茶”“火锅”。留空则返回该范围全部明细。',
            },
            'limit': {'type': 'integer', 'description': '返回条数，默认 20，最大 20。'},
          },
          'required': ['range'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'ledger_top_names',
        'description':
            '按名称汇总，返回花得最多的几项。'
            '回答“花在哪了”“最贵的是什么”用它，不要用明细自己算。',
        'parameters': {
          'type': 'object',
          'properties': {
            'range': {
              'type': 'string',
              'enum': ranges,
              'description': _rangeDesc,
            },
            'limit': {'type': 'integer', 'description': '返回项数，默认 5，最大 10。'},
          },
          'required': ['range'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'budget_status',
        'description':
            '读取当前预算、本月剩余、本月每日可用，以及本周总额、'
            '本周额度和本周每日可用。回答“还剩多少”“本周额度”用它。',
        'parameters': {'type': 'object', 'properties': {}},
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'add_entries',
        'description':
            '用户明确要求记账时，生成 1-5 条待确认草稿。'
            '不会直接写入账本，必须由用户在界面上确认；调用后不要说已经记好。',
        'parameters': {
          'type': 'object',
          'properties': {
            'entries': {
              'type': 'array',
              'minItems': 1,
              'maxItems': 5,
              'items': {
                'type': 'object',
                'properties': {
                  'name': {'type': 'string', 'description': '账目名称，1-30 个字。'},
                  'amount': {
                    'type': 'number',
                    'description':
                        '金额，单位元，大于 0；返现、退款、优惠要先从支出里扣掉，填实际净支出。',
                  },
                  'date': {
                    'type': 'string',
                    'description': 'yyyy-MM-dd，默认今天；不能晚于今天，最多回看一年。',
                  },
                  'note': {'type': 'string', 'description': '可选备注，最多 60 个字。'},
                },
                'required': ['name', 'amount'],
              },
            },
          },
          'required': ['entries'],
        },
      },
    },
  ];

  Map<String, dynamic> execute(String name, Map<String, dynamic> args) {
    return switch (name) {
      'ledger_summary' => _summary(args),
      'ledger_search' => _search(args),
      'ledger_top_names' => _topNames(args),
      'budget_status' => _budgetStatus(),
      'add_entries' => _addEntries(args),
      _ => throw ToolException('没有这个工具：$name'),
    };
  }

  Map<String, dynamic> _summary(Map<String, dynamic> args) {
    final range = _range(args['range']);
    final rows = _inRange(range.start, range.end);
    final total = rows.fold(0.0, (s, e) => s + e.amount);
    final days = range.end.difference(range.start).inDays + 1;
    return {
      'from': Entry.dateKey(range.start),
      'to': Entry.dateKey(range.end),
      'total': _round(total),
      'count': rows.length,
      'days': days,
      'avg_per_day': _round(total / days),
    };
  }

  Map<String, dynamic> _search(Map<String, dynamic> args) {
    final range = _range(args['range']);
    final keyword = args['keyword'] is String
        ? (args['keyword'] as String).trim()
        : '';
    final limit = _limit(args['limit'], 20, 20);
    final matched =
        _inRange(range.start, range.end)
            .where(
              (e) =>
                  keyword.isEmpty ||
                  e.name.toLowerCase().contains(keyword.toLowerCase()),
            )
            .toList()
          ..sort((a, b) {
            final byDate = b.date.compareTo(a.date);
            return byDate != 0 ? byDate : (b.id ?? 0).compareTo(a.id ?? 0);
          });
    final shown = matched.take(limit).toList();
    return {
      'from': Entry.dateKey(range.start),
      'to': Entry.dateKey(range.end),
      'keyword': keyword,
      'count': matched.length,
      'total': _round(matched.fold(0.0, (s, e) => s + e.amount)),
      'truncated': matched.length > shown.length,
      'entries': [
        for (final e in shown)
          {
            'name': e.name,
            'amount': _round(e.amount),
            'date': Entry.dateKey(e.date),
          },
      ],
    };
  }

  Map<String, dynamic> _topNames(Map<String, dynamic> args) {
    final range = _range(args['range']);
    final limit = _limit(args['limit'], 5, 10);
    final sums = <String, ({double total, int count})>{};
    for (final e in _inRange(range.start, range.end)) {
      final key = e.name.trim();
      final prev = sums[key];
      sums[key] = (
        total: (prev?.total ?? 0) + e.amount,
        count: (prev?.count ?? 0) + 1,
      );
    }
    final sorted = sums.entries.toList()
      ..sort((a, b) => b.value.total.compareTo(a.value.total));
    return {
      'from': Entry.dateKey(range.start),
      'to': Entry.dateKey(range.end),
      'names': [
        for (final x in sorted.take(limit))
          {
            'name': x.key,
            'total': _round(x.value.total),
            'count': x.value.count,
          },
      ],
    };
  }

  Map<String, dynamic> _budgetStatus() {
    final today = app.today;
    final weekStart = DateTime(today.year, today.month, app.weekBlockStart);
    final weekEnd = DateTime(today.year, today.month, app.weekBlockEnd);
    return {
      'budget': _round(app.budget),
      'month_total': _round(app.monthTotal),
      'month_remain': _round(app.remain),
      'days_left': app.daysLeft,
      'daily': _round(app.daily),
      'week_from': Entry.dateKey(weekStart),
      'week_to': Entry.dateKey(weekEnd),
      'week_total': _round(app.weekTotal),
      'week_base': _round(app.weekBase),
      'week_remain': _round(app.weekRemain),
      'week_daily': _round(app.weekDaily),
      'week_days_left': app.weekDaysLeft,
    };
  }

  Map<String, dynamic> _addEntries(Map<String, dynamic> args) {
    if (pending.isNotEmpty) {
      throw const ToolException('已经有一组待确认的记账，等用户先处理');
    }
    final raw = args['entries'];
    if (raw is! List || raw.isEmpty) {
      throw const ToolException('entries 需要 1-5 条');
    }
    if (raw.length > 5) {
      throw const ToolException('一次最多起草 5 条');
    }

    final drafts = <DraftEntry>[];
    for (final item in raw) {
      if (item is! Map) throw const ToolException('每条记录必须是对象');
      drafts.add(_draftFrom(item.cast<String, dynamic>()));
    }
    pending = drafts;

    return {
      'status': 'pending_confirmation',
      'count': drafts.length,
      'note': '还没有记账，用户在界面上确认后才会写入。',
      'entries': [
        for (final d in drafts)
          {
            'name': d.name,
            'amount': _round(d.amount),
            'date': Entry.dateKey(d.date),
            if (d.note != null) 'note': d.note,
          },
      ],
    };
  }

  DraftEntry _draftFrom(Map<String, dynamic> item) {
    final nameRaw = item['name'];
    if (nameRaw is! String) throw const ToolException('name 必须是字符串');
    final name = nameRaw.trim();
    if (name.runes.isEmpty || name.runes.length > 30) {
      throw const ToolException('name 需要 1-30 个字');
    }

    final amountRaw = item['amount'];
    if (amountRaw is! num) throw const ToolException('amount 必须是数字');
    final amount = amountRaw.toDouble();
    if (!amount.isFinite || amount <= 0 || amount > 1000000) {
      throw const ToolException('amount 需要大于 0 且不超过 1000000');
    }
    final rounded = (amount * 100).round() / 100;
    if (rounded <= 0) {
      throw const ToolException('amount 太小，至少 0.01');
    }

    final today = app.today;
    var date = today;
    final dateRaw = item['date'];
    if (dateRaw is String && dateRaw.trim().isNotEmpty) {
      final text = dateRaw.trim();
      final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
      if (m == null) throw const ToolException('date 需要 yyyy-MM-dd');
      final y = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final d = int.parse(m.group(3)!);
      final parsed = DateTime(y, mo, d);
      if (parsed.year != y || parsed.month != mo || parsed.day != d) {
        throw const ToolException('date 不是有效日期');
      }
      date = parsed;
    } else if (dateRaw != null && dateRaw is! String) {
      throw const ToolException('date 需要 yyyy-MM-dd');
    }

    if (date.isAfter(today)) {
      throw const ToolException('date 不能晚于今天');
    }
    if (date.isBefore(today.subtract(const Duration(days: 365)))) {
      throw const ToolException('date 最多回看一年');
    }

    final noteRaw = item['note'];
    final noteText = noteRaw is String ? noteRaw.trim() : '';
    final note = noteText.isEmpty
        ? null
        : String.fromCharCodes(noteText.runes.take(60));

    return DraftEntry(
      name: name,
      amount: rounded,
      date: date,
      note: note,
      source: 'ai',
    );
  }

  ({DateTime start, DateTime end}) _range(Object? raw) {
    final range = raw is String ? raw : '';
    final today = app.today;
    switch (range) {
      case 'today':
        return (start: today, end: today);
      case 'this_week':
        return (
          start: DateTime(today.year, today.month, app.weekBlockStart),
          end: today,
        );
      case 'this_month':
        return (start: DateTime(today.year, today.month, 1), end: today);
      case 'last_month':
        return (
          start: DateTime(today.year, today.month - 1, 1),
          end: DateTime(today.year, today.month, 0),
        );
      case 'last_7_days':
        return (start: today.subtract(const Duration(days: 6)), end: today);
      default:
        throw ToolException('range 只能是 ${ranges.join(" / ")}');
    }
  }

  List<Entry> _inRange(DateTime start, DateTime end) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    return app.entries.where((entry) {
      final d = DateTime(entry.date.year, entry.date.month, entry.date.day);
      return !d.isBefore(s) && !d.isAfter(e);
    }).toList();
  }

  int _limit(Object? raw, int fallback, int max) {
    final n = raw is num ? raw.toInt() : fallback;
    if (n < 1) return 1;
    if (n > max) return max;
    return n;
  }

  double _round(double v) => (v * 100).round() / 100;
}

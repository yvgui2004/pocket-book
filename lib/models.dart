/// 一条已落库的账目。
class Entry {
  final int? id;
  final String name;
  final double amount;
  final DateTime date;

  /// 来源：manual（本地正则/补记）或 ai（模型解析）。
  final String source;

  Entry({
    this.id,
    required this.name,
    required this.amount,
    required this.date,
    this.source = 'manual',
  });

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'amount': amount,
    'date': dateKey(date),
    'source': source,
  };

  factory Entry.fromMap(Map<String, Object?> m) => Entry(
    id: m['id'] as int?,
    name: m['name'] as String,
    amount: (m['amount'] as num).toDouble(),
    date: DateTime.parse(m['date'] as String),
    source: (m['source'] as String?) ?? 'manual',
  );

  static String dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// 待确认的账目草稿。每条自带日期，支持一句话跨天。
class DraftEntry {
  final String name;
  final double amount;
  final DateTime date;

  /// 原句片段，确认卡展示用。
  final String? note;
  final String source;

  const DraftEntry({
    required this.name,
    required this.amount,
    required this.date,
    this.note,
    this.source = 'manual',
  });

  DraftEntry copyWith({
    String? name,
    double? amount,
    DateTime? date,
    String? note,
    String? source,
  }) => DraftEntry(
    name: name ?? this.name,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    note: note ?? this.note,
    source: source ?? this.source,
  );
}

class ParseItem {
  final String name;
  final double amount;
  final bool ok;
  const ParseItem(this.name, this.amount, this.ok);
}

/// 问账本的一条历史记录，存本地 settings 表。
class AskRecord {
  final String question;
  final String answer;
  final List<String> tools;
  final DateTime at;

  const AskRecord({
    required this.question,
    required this.answer,
    this.tools = const [],
    required this.at,
  });

  Map<String, Object?> toMap() => {
    'q': question,
    'a': answer,
    't': tools,
    'at': at.toIso8601String(),
  };

  factory AskRecord.fromMap(Map<String, dynamic> m) => AskRecord(
    question: '${m['q'] ?? ''}',
    answer: '${m['a'] ?? ''}',
    tools: (m['t'] as List?)?.map((e) => '$e').toList() ?? const [],
    at: DateTime.tryParse('${m['at'] ?? ''}') ?? DateTime.now(),
  );
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'amount.dart';
import 'date_parser.dart';
import 'models.dart';

/// 从导出的 SQLite 快照读出来的账本。
class ImportedLedger {
  final List<Entry> entries;
  final double? budget;

  const ImportedLedger(this.entries, {this.budget});

  DateTime? get firstDate => entries.isEmpty
      ? null
      : entries.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);

  DateTime? get lastDate => entries.isEmpty
      ? null
      : entries.map((e) => e.date).reduce((a, b) => a.isAfter(b) ? a : b);
}

/// 通过系统文件选择器挑一个账本快照，复制到缓存后只读解析。
class LedgerImport {
  static const _channel = MethodChannel('pocket_book/export');

  /// 取消返回 null；设备不支持时抛 [MissingPluginException]。
  static Future<ImportedLedger?> pickAndRead() async {
    final path = await _channel.invokeMethod<String>('pickDatabase');
    if (path == null || path.isEmpty) return null;
    try {
      return await readDatabase(path);
    } finally {
      try {
        await File(path).delete();
      } catch (_) {
        // 缓存文件删不掉不影响导入。
      }
    }
  }

  /// 只读打开快照；不是账本库时抛 [FormatException]。
  static Future<ImportedLedger> readDatabase(String path) async {
    final db = await openDatabase(path, readOnly: true, singleInstance: false);
    try {
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
      );
      if (tables.isEmpty) {
        throw const FormatException('这个文件里没有账本表');
      }

      final hasSource = (await db.rawQuery('PRAGMA table_info(entries)'))
          .any((c) => c['name'] == 'source');
      final rows = await db.query('entries', orderBy: 'date ASC, id ASC');
      final entries = <Entry>[];
      var invalidRows = 0;
      for (final row in rows) {
        try {
          final name = (row['name'] as String).trim();
          final amount = normalizeAmount(row['amount'] as num);
          final date = parseLedgerDate(row['date'] as String);
          if (name.isEmpty || amount == null || date == null) {
            invalidRows++;
            continue;
          }
          entries.add(
            Entry(
              name: name,
              amount: amount,
              date: DateTime(date.year, date.month, date.day),
              source: hasSource && row['source'] == 'ai' ? 'ai' : 'manual',
            ),
          );
        } catch (_) {
          invalidRows++;
        }
      }
      if (invalidRows > 0) {
        throw FormatException('账本里有 $invalidRows 条无效记录，未导入任何数据');
      }

      double? budget;
      try {
        final b = await db.query(
          'settings',
          columns: ['value'],
          where: 'key = ?',
          whereArgs: ['budget'],
          limit: 1,
        );
        if (b.isNotEmpty) {
          budget = parseAmount('${b.first['value']}');
          if (budget == null) {
            throw const FormatException('账本预算无效，未导入任何数据');
          }
        }
      } catch (e) {
        if (e is FormatException) rethrow;
        budget = null;
      }
      return ImportedLedger(entries, budget: budget);
    } finally {
      await db.close();
    }
  }
}

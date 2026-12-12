import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

class DB {
  static Database? _db;

  static const _dbName = 'pocket_book.db';

  static Future<String> databasePath() async =>
      join(await getDatabasesPath(), _dbName);

  /// 导出前调用：关闭连接把 WAL 落盘，下次访问会自动重开。
  static Future<void> close() async {
    final db = _db;
    _db = null;
    await db?.close();
  }

  static Future<Database> get instance async {
    if (_db != null) return _db!;
    final path = await databasePath();
    _db = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            amount REAL NOT NULL,
            date TEXT NOT NULL,
            source TEXT NOT NULL DEFAULT 'manual'
          )
        ''');
        await db.execute(
          'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // 只加列，不改动已有数据。老版本没有来源标记，统一按手动记账算。
          await db.execute(
            "ALTER TABLE entries ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'",
          );
        }
      },
    );
    return _db!;
  }

  static Future<List<Entry>> loadEntries() async {
    final db = await instance;
    final rows = await db.query('entries', orderBy: 'date ASC, id ASC');
    return rows.map(Entry.fromMap).toList();
  }

  static Future<Entry> insertEntry(Entry e) async =>
      (await insertEntries([e])).single;

  /// 一批账目在同一个事务里写入，任何一条失败都整批回滚。
  static Future<List<Entry>> insertEntries(List<Entry> items) async {
    final db = await instance;
    return db.transaction((txn) async {
      final saved = <Entry>[];
      for (final e in items) {
        final map = e.toMap()..remove('id');
        final id = await txn.insert('entries', map);
        saved.add(
          Entry(
            id: id,
            name: e.name,
            amount: e.amount,
            date: e.date,
            source: e.source,
          ),
        );
      }
      return saved;
    });
  }

  static Future<void> deleteEntry(int id) async {
    final db = await instance;
    await db.delete('entries', where: 'id = ?', whereArgs: [id]);
  }

  /// 批量撤销也必须原子完成，避免数据库里只撤销了一半。
  static Future<void> deleteEntries(Iterable<int> ids) async {
    final db = await instance;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.delete('entries', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  /// 覆盖导入：清空后整批写入，返回带新 id 的条目。
  static Future<List<Entry>> replaceAll(List<Entry> items) async {
    final db = await instance;
    return db.transaction((txn) async {
      await txn.delete('entries');
      final saved = <Entry>[];
      for (final e in items) {
        final map = e.toMap()..remove('id');
        final id = await txn.insert('entries', map);
        saved.add(
          Entry(
            id: id,
            name: e.name,
            amount: e.amount,
            date: e.date,
            source: e.source,
          ),
        );
      }
      return saved;
    });
  }

  static Future<Map<String, String>> loadSettings() async {
    final db = await instance;
    final rows = await db.query('settings');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  static Future<void> saveSetting(String key, String value) async {
    final db = await instance;
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

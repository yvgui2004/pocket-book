import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/db.dart';
import 'package:pocket_book/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('pocket_book_writes_');
    await databaseFactory.setDatabasesPath(dir.path);
    await DB.close();
  });

  tearDown(() async {
    await DB.close();
    await dir.delete(recursive: true);
  });

  Future<void> rejectEntry(String name) async {
    final db = await DB.instance;
    await db.execute('''
      CREATE TRIGGER reject_entry BEFORE INSERT ON entries
      WHEN NEW.name = '$name'
      BEGIN SELECT RAISE(ABORT, 'injected insert failure'); END
    ''');
  }

  test('一批草稿第二条失败时数据库和内存都不留下第一条', () async {
    await DB.instance;
    await rejectEntry('坏记录');
    final app = AppState();

    await expectLater(
      () => app.addDrafts([
        DraftEntry(name: '好记录', amount: 10, date: DateTime(2026, 12, 12)),
        DraftEntry(name: '坏记录', amount: 20, date: DateTime(2026, 12, 12)),
      ]),
      throwsA(isA<DatabaseException>()),
    );

    expect(app.entries, isEmpty);
    expect(await DB.loadEntries(), isEmpty);
  });

  test('合并导入一批失败时数据库和内存都不留下部分记录', () async {
    await DB.instance;
    await rejectEntry('坏记录');
    final app = AppState();

    await expectLater(
      () => app.mergeEntries([
        Entry(name: '好记录', amount: 10, date: DateTime(2026, 12, 12)),
        Entry(name: '坏记录', amount: 20, date: DateTime(2026, 12, 12)),
      ]),
      throwsA(isA<DatabaseException>()),
    );

    expect(app.entries, isEmpty);
    expect(await DB.loadEntries(), isEmpty);
  });

  test('覆盖导入失败时预置账目的数据库和内存都保持不变', () async {
    final app = AppState(saveSetting: (_, _) async {});
    final existing = await app.addDrafts([
      DraftEntry(name: '原有账', amount: 88, date: DateTime(2026, 12, 11)),
    ]);
    await rejectEntry('坏记录');

    await expectLater(
      () => app.replaceEntries([
        Entry(name: '新记录', amount: 10, date: DateTime(2026, 12, 12)),
        Entry(name: '坏记录', amount: 20, date: DateTime(2026, 12, 12)),
      ]),
      throwsA(isA<DatabaseException>()),
    );

    expect(app.entries.map((e) => e.id), existing.map((e) => e.id));
    expect(app.entries.single.name, '原有账');
    final persisted = await DB.loadEntries();
    expect(persisted, hasLength(1));
    expect(persisted.single.name, '原有账');
  });

  test('批量撤销第二条删除失败时两条记录都保留', () async {
    final app = AppState();
    final added = await app.addDrafts([
      DraftEntry(name: '第一笔', amount: 10, date: DateTime(2026, 12, 12)),
      DraftEntry(name: '第二笔', amount: 20, date: DateTime(2026, 12, 12)),
    ]);
    final db = await DB.instance;
    await db.execute('''
      CREATE TRIGGER reject_delete BEFORE DELETE ON entries
      WHEN OLD.id = ${added.last.id}
      BEGIN SELECT RAISE(ABORT, 'injected delete failure'); END
    ''');

    await expectLater(
      () => app.deleteEntries(added.map((e) => e.id!)),
      throwsA(isA<DatabaseException>()),
    );

    expect(app.entries.map((e) => e.id), added.map((e) => e.id));
    expect(await DB.loadEntries(), hasLength(2));
  });

  test('单条删除持久化失败时不提前移除内存记录', () async {
    final app = AppState(deleteEntry: (_) async => throw StateError('磁盘失败'));
    app.entries = [
      Entry(id: 1, name: '奶茶', amount: 12, date: DateTime(2026, 12, 12)),
    ];

    await expectLater(() => app.deleteEntry(1), throwsStateError);

    expect(app.entries.single.id, 1);
  });
}

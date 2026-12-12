import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/import.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<String> makeSnapshot(
    Directory dir, {
    bool withEntries = true,
    bool withInvalidEntry = false,
    String invalidDate = 'not-a-date',
    String budget = '1200',
  }) async {
    final path = '${dir.path}/ledger.db';
    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          if (withEntries) {
            await db.execute(
              'CREATE TABLE entries ('
              'id INTEGER PRIMARY KEY AUTOINCREMENT, '
              'name TEXT NOT NULL, amount REAL NOT NULL, '
              "date TEXT NOT NULL, source TEXT NOT NULL DEFAULT 'manual')",
            );
          } else {
            await db.execute('CREATE TABLE other (id INTEGER)');
          }
          await db.execute(
            'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    if (withEntries) {
      await db.insert('entries', {
        'name': '奶茶',
        'amount': 20.0,
        'date': '2026-12-04',
        'source': 'ai',
      });
      if (withInvalidEntry) {
        await db.insert('entries', {
          'name': '坏记录',
          'amount': 30.0,
          'date': invalidDate,
          'source': 'manual',
        });
      }
    }
    await db.insert('settings', {'key': 'budget', 'value': budget});
    await db.close();
    return path;
  }

  test('readDatabase 读取真实 SQLite 快照', () async {
    final dir = await Directory.systemTemp.createTemp('pocket_book_import_');
    addTearDown(() => dir.delete(recursive: true));
    final path = await makeSnapshot(dir);

    final ledger = await LedgerImport.readDatabase(path);

    expect(ledger.entries, hasLength(1));
    expect(ledger.entries.single.name, '奶茶');
    expect(ledger.entries.single.amount, 20);
    expect(ledger.entries.single.source, 'ai');
    expect(ledger.budget, 1200);
  });

  test('混合有效和无效记录时整包拒绝并报告无效行数', () async {
    final dir = await Directory.systemTemp.createTemp('pocket_book_mixed_');
    addTearDown(() => dir.delete(recursive: true));
    final path = await makeSnapshot(dir, withInvalidEntry: true);

    await expectLater(
      () => LedgerImport.readDatabase(path),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('1 条无效记录'),
        ),
      ),
    );
  });

  test('导入拒绝会被 DateTime 规范化的非法日历日期', () async {
    for (final invalidDate in ['2026-02-30', '2026-13-01', '2026-00-10']) {
      final dir = await Directory.systemTemp.createTemp('pocket_book_date_');
      addTearDown(() => dir.delete(recursive: true));
      final path = await makeSnapshot(
        dir,
        withInvalidEntry: true,
        invalidDate: invalidDate,
      );

      await expectLater(
        () => LedgerImport.readDatabase(path),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('1 条无效记录'),
          ),
        ),
        reason: '$invalidDate 必须整包拒绝',
      );
    }
  });

  test('导入预算必须有限且在允许范围内', () async {
    final dir = await Directory.systemTemp.createTemp('pocket_book_budget_');
    addTearDown(() => dir.delete(recursive: true));
    final path = await makeSnapshot(dir, budget: 'Infinity');

    await expectLater(
      () => LedgerImport.readDatabase(path),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('预算无效'),
        ),
      ),
    );
  });

  test('pickAndRead 走 MethodChannel 并删掉临时文件', () async {
    final dir = await Directory.systemTemp.createTemp('pocket_book_pick_');
    addTearDown(() => dir.delete(recursive: true));
    final path = await makeSnapshot(dir);

    const channel = MethodChannel('pocket_book/export');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pickDatabase');
      return path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final ledger = await LedgerImport.pickAndRead();

    expect(ledger, isNotNull);
    expect(ledger!.entries.single.name, '奶茶');
    expect(File(path).existsSync(), isFalse);
  });

  test('不是账本库时抛 FormatException', () async {
    final dir = await Directory.systemTemp.createTemp('pocket_book_bad_');
    addTearDown(() => dir.delete(recursive: true));
    final path = await makeSnapshot(dir, withEntries: false);

    expect(
      () => LedgerImport.readDatabase(path),
      throwsA(isA<FormatException>()),
    );
  });
}

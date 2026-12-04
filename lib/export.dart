import 'package:flutter/services.dart';

import 'db.dart';

enum ExportStatus { saved, cancelled, unsupported, failed }

/// 把账本库导出成一份 SQLite 快照，交给系统「另存为」选择位置。
///
/// 导出前先关库，保证 WAL 已经落盘；关掉的库会在下次访问时自动重开。
class LedgerExport {
  static const _channel = MethodChannel('pocket_book/export');

  static Future<ExportStatus> exportDatabase() async {
    final path = await DB.databasePath();
    await DB.close();

    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final name = 'pocket_book_${now.year}$month$day.db';

    try {
      final result = await _channel.invokeMethod<String>('exportDatabase', {
        'path': path,
        'name': name,
      });
      return switch (result) {
        'saved' => ExportStatus.saved,
        'cancelled' => ExportStatus.cancelled,
        _ => ExportStatus.failed,
      };
    } on MissingPluginException {
      return ExportStatus.unsupported;
    } on PlatformException {
      return ExportStatus.failed;
    }
  }
}

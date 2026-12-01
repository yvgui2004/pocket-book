import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';

void main() {
  late AppState app;

  setUp(() {
    app = AppState();
    app.entries = [
      Entry(id: 1, name: '奶茶', amount: 10.5, date: DateTime(2026, 11, 10)),
      Entry(id: 2, name: '面包', amount: 10.55, date: DateTime(2026, 11, 11)),
      Entry(id: 3, name: '牛肉面', amount: 11.2, date: DateTime(2026, 11, 21)),
      Entry(id: 4, name: '超市', amount: 105, date: DateTime(2026, 10, 5)),
      Entry(id: 5, name: '电影', amount: 20, date: DateTime(2026, 11, 20)),
      Entry(id: 6, name: '咖啡', amount: 9.9, date: DateTime(2026, 9, 9)),
    ];
  });

  List<int> ids(String q) =>
      app.searchEntries(q).map((e) => e.id!).toList();

  test('小数按金额搜，不再被当成 10月5日', () {
    expect(ids('10.5'), containsAll([1, 2]));
    expect(ids('10.5'), isNot(contains(4)));
  });

  test('小数精确匹配', () {
    expect(ids('9.9'), [6]);
    expect(ids('10.50'), [1]);
  });

  test('日期仍可用 - / 月日 搜', () {
    expect(ids('10-5'), [4]);
    expect(ids('10/5'), [4]);
    expect(ids('10月5日'), [4]);
    expect(ids('11-20'), [5]);
  });

  test('全角数字和小圆点归一化', () {
    expect(AppState.parseTerms('１０．５'), ['10.5']);
    expect(ids('１０．５'), containsAll([1, 2]));
    expect(ids('10。5'), containsAll([1, 2]));
  });

  test('¥ 前缀、元 后缀仍可用', () {
    expect(ids('¥10.5'), containsAll([1, 2]));
    expect(ids('20元'), [5]);
  });
}

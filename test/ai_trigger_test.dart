import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/agent/trigger.dart';
import 'package:pocket_book/parser.dart';

bool triggers(String s) => shouldUseAi(s, parseInput(s)).needed;

void main() {
  group('本地解析已经够好时不打扰模型', () {
    test('常规多笔', () {
      expect(triggers('炒饭10 奶茶5'), isFalse);
    });

    test('名称和金额分开写', () {
      expect(triggers('咖啡 18'), isFalse);
    });

    test('带小数', () {
      expect(triggers('超市88.5'), isFalse);
    });

    test('合法长品名', () {
      expect(triggers('星巴克大杯燕麦拿铁38'), isFalse);
      expect(triggers('麦当劳巨无霸套餐加可乐45'), isFalse);
    });

    test('时段词是品名的一部分', () {
      expect(triggers('下午茶38'), isFalse);
      expect(triggers('早餐12'), isFalse);
    });
  });

  group('本地解析不可信时交给模型', () {
    test('有片段没解析出金额', () {
      expect(triggers('昨天 火锅258'), isTrue);
    });

    test('整句被当成了品名（时间词）', () {
      expect(triggers('昨天和同事吃火锅一共258'), isTrue);
    });

    test('分摊语义', () {
      expect(triggers('三个人吃火锅AA一共258'), isTrue);
      expect(triggers('打车和地铁平摊46'), isTrue);
    });

    test('名称里残留数字', () {
      expect(triggers('3D打印笔35'), isTrue);
    });

    test('句子级长度', () {
      expect(triggers('今天中午在公司楼下便利店买了饭团和咖啡一共32'), isTrue);
    });

    test('日期写法', () {
      expect(triggers('12月3日房租1800'), isTrue);
      expect(triggers('3号理发30'), isTrue);
    });
  });

  test('空输入不触发', () {
    expect(triggers('   '), isFalse);
  });
}

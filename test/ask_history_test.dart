import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';

void main() {
  test('问答历史去重、倒序、最多 8 条', () async {
    String? saved;
    final app = AppState(
      clock: () => DateTime(2026, 12, 4, 12),
      saveSetting: (key, value) async {
        if (key == 'askHistory') saved = value;
      },
    );

    for (var i = 0; i < 10; i++) {
      await app.addAskRecord(
        AskRecord(question: 'q$i', answer: 'a$i', at: DateTime(2026, 12, 4)),
      );
    }
    expect(app.askHistory, hasLength(8));
    expect(app.askHistory.first.question, 'q9');
    expect(app.askHistory.last.question, 'q2');

    await app.addAskRecord(
      AskRecord(question: 'q5', answer: '新答案', at: DateTime(2026, 12, 4)),
    );
    expect(app.askHistory.first.question, 'q5');
    expect(app.askHistory.first.answer, '新答案');
    expect(app.askHistory.where((r) => r.question == 'q5'), hasLength(1));
    expect(saved, contains('q5'));

    await app.clearAskHistory();
    expect(app.askHistory, isEmpty);
    expect(saved, '[]');
  });
}

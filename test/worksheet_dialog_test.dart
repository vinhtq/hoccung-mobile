import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/models.dart';
import 'package:hoccung/widgets/worksheet_dialog.dart';
import 'package:material_ui/material_ui.dart';

Book _book() => Book.fromJson({
  'series_name': 'Kết nối tri thức',
  'grade': 2,
  'week': 15,
  'current': {'chapter': 'kntt.2.4', 'lesson': 1},
  'chapters': [
    {
      'code': 'kntt.2.3',
      'n': 3,
      'name': 'Phép cộng, phép trừ có nhớ',
      'status': 'done',
      'lessons': [
        {
          'n': 1,
          'name': 'Phép cộng có nhớ',
          'skills': [
            {'code': 'm2.add_carry', 'name': 'Cộng có nhớ', 'level': 'ok'},
          ],
        },
      ],
    },
    {
      'code': 'kntt.2.4',
      'n': 4,
      'name': 'Hình học và đo lường',
      'status': 'current',
      'lessons': [
        {
          'n': 1,
          'name': 'Ngày, giờ',
          'skills': [
            {'code': 'm2.clock', 'name': 'Xem đồng hồ', 'level': 'new'},
            {'code': 'm2.calendar', 'name': 'Xem lịch', 'level': 'new'},
          ],
        },
      ],
    },
  ],
});

void main() {
  test('chapters become topic groups, each skill once', () {
    final groups = topicGroups(_book(), const []);
    expect(groups.map((g) => g.status), ['done', 'current']);
    expect(groups[1].topics.map((t) => t.code), ['m2.clock', 'm2.calendar']);
  });

  test('without a book: only the skills of the grade of the learner', () {
    const skills = [
      (code: 'm1.a', name: 'A', grade: 1),
      (code: 'm2.b', name: 'B', grade: 2),
      (code: 'm12.c', name: 'C', grade: 12),
    ];
    expect(topicGroups(null, skills, grade: 12).map((g) => g.title), ['Lớp 12']);
    expect(topicGroups(null, skills, grade: 2).single.topics.map((t) => t.code), ['m2.b']);
    // no topics for grade 7 yet: the nearest grade below
    expect(topicGroups(null, skills, grade: 7).map((g) => g.title), ['Lớp 2']);
  });

  testWidgets('pick the current chapter and the previous one, hard questions', (tester) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WorksheetRequest? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => got = await showDialog<WorksheetRequest>(
              context: context,
              builder: (_) => WorksheetDialog(groups: topicGroups(_book(), const [])),
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tự chọn chủ đề'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Chương đang học'));
    await tester.tap(find.text('+ Ôn chương trước'));
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 3/6'), findsOneWidget);

    await tester.tap(find.text('15 câu'));
    await tester.tap(find.text('Khó'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo phiếu'));
    await tester.pumpAndSettle();
    expect(got?.count, 15);
    expect(got?.difficulty, 'hard');
    expect(got?.skills, ['m2.clock', 'm2.calendar', 'm2.add_carry']);
  });
}

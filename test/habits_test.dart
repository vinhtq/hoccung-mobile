import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/fun.dart';
import 'package:hoccung/api/habits.dart';
import 'package:hoccung/api/models.dart';

void main() {
  test('a mock test result keeps its quarter-point mark', () {
    final r = RunResult.fromJson({
      'kind': 'mock',
      'score': 6.25,
      'right': 25,
      'total': 40,
      'best': 7.5,
      'reward': null,
    });
    expect(r.mark, 6.25);
    expect(r.bestMark, 7.5);
    expect(r.right, 25);
    final m = RunResult.fromJson({
      'kind': 'mistakes',
      'hits': 2,
      'total': 2,
      'fixed': ['Phương trình'],
      'reward': null,
    });
    expect(m.fixed, ['Phương trình']);
  });

  test('the mistake notebook and the shop parse', () {
    final b = MistakeBook.fromJson({
      'open': [
        {
          'id': 'm1',
          'skill': 'm8.linear_equation',
          'name': 'Phương trình bậc nhất',
          'subject': 'math',
          'times': 2,
          'streak': 1,
          'need': 2,
          'ready': true,
          'ready_at': '2026-12-24T10:00:00+00:00',
          'fixed_at': null,
          'examples': [
            {
              'prompt': r'Giải $2x + 1 = 5$',
              'kind': 'number',
              'answer': '3',
              'solution': {'display': '2', 'tex': '2'},
            },
          ],
        },
      ],
      'ready': 1,
      'fixed': [],
      'fixed_week': 0,
      'need': 2,
      'stars': 2,
    });
    expect(b.open.single.examples.single.solution.display, '2');
    expect(b.open.single.ready, isTrue);

    final s = Shop.fromJson({
      'fun': true,
      'stars': 50,
      'balance': 25,
      'wear': {
        'glasses': {'id': 'kinh_ram', 'slot': 'glasses', 'emoji': '🕶️', 'name': 'Kính râm', 'price': 25},
      },
      'slots': ['hat', 'glasses'],
      'items': [
        {
          'id': 'kinh_ram',
          'slot': 'glasses',
          'emoji': '🕶️',
          'name': 'Kính râm',
          'price': 25,
          'owned': true,
          'worn': true,
        },
      ],
    });
    expect(s.wear['glasses']!.emoji, '🕶️');
    expect(s.items.single.worn, isTrue);
  });

  test('the exam plan and reminders parse', () {
    final p = ExamPlan.fromJson({
      'exam': {'name': 'Kỳ thi tốt nghiệp THPT', 'date': '2027-06-11', 'days': 169, 'approx': true},
      'grade': 12,
      'subject': 'math',
      'subjects': ['math', 'physics'],
      'scope': {
        'grades': [11, 12],
        'total': 10,
        'strong': 1,
        'learning': 2,
        'weak': 1,
        'new': 6,
      },
      'skills': [],
      'weeks': [
        {
          'n': 1,
          'start': '2026-12-21',
          'end': '2026-12-27',
          'current': true,
          'kind': 'learn',
          'title': 'Học chắc: Đạo hàm',
          'skills': [
            {'code': 'm12.derivative', 'name': 'Đạo hàm', 'level': 'weak'},
          ],
          'mocks': 0,
        },
      ],
      'mock': {'questions': 20, 'minutes': 45, 'stars': 3, 'note': 'Đề do Học cùng tạo'},
      'mocks': [
        {'day': '2026-12-24', 'score': 6.5, 'right': 13, 'total': 20},
      ],
    });
    expect(p.weeks.single.skills.single.level, 'weak');
    expect(p.mocks.single.score, 6.5);
    expect(p.fresh, 6);

    final r = Reminders.fromJson({
      'on': true,
      'time': '19:00',
      'items': [
        {
          'id': 'day:2026-12-24',
          'at': '2026-12-24T19:00:00+07:00',
          'title': 'Giữ chuỗi 3 ngày 🔥',
          'body': '…',
        },
      ],
    });
    expect(r.items.single.at.toUtc().hour, 12);
  });

  test('an answer reports the mistake notebook and a reached goal', () {
    final a = AttemptResult.fromJson({
      'status': 'graded',
      'correct': true,
      'feedback': '',
      'tries': 1,
      'done': true,
      'reward': {
        'added': 1,
        'stars': 60,
        'goal_done': {'title': 'Đi công viên', 'target': 50},
      },
      'mistake': {
        'skill': 'm8.linear_equation',
        'name': 'Phương trình',
        'streak': 2,
        'need': 2,
        'fixed': true,
      },
    });
    expect(a.reward!.goalDone, 'Đi công viên');
    expect(a.mistakeFixed, 'Phương trình');
  });
}

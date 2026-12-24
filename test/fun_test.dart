import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/fun.dart';
import 'package:hoccung/widgets/games.dart';

void main() {
  test('today, map and run results parse', () {
    final t = FunToday.fromJson({
      'fun': true,
      'quests': [
        {'id': 'correct', 'emoji': '✅', 'title': 'Làm đúng 5 câu', 'progress': 2, 'goal': 5, 'done': false},
      ],
      'quests_bonus': {'stars': 3, 'ready': false, 'claimed': false},
      'streak': 4,
      'chest': {
        'week': '2026-W52',
        'need': 4,
        'have': 2,
        'days': [
          for (var i = 0; i < 7; i++) {'day': 'd$i', 'active': i < 2},
        ],
        'stars': 5,
        'ready': false,
        'claimed': false,
      },
      'best': {'math_race': 12},
      'exam': null,
      'interests': [
        {'id': 'bong_da', 'emoji': '⚽', 'name': 'Bóng đá'},
      ],
    });
    expect(t.streak, 4);
    expect(t.chestDays.where((d) => d).length, 2);
    expect(t.best['math_race'], 12);
    expect(t.interests.single.name, 'Bóng đá');

    final m = FunMap.fromJson({
      'grade': 2,
      'stages': [
        {
          'code': 'kntt.2.1',
          'n': 1,
          'name': 'Chương 1',
          'island': '🏝️',
          'skills': [
            {'code': 'm2.add', 'name': 'Cộng', 'level': 'strong'},
          ],
          'strong': 1,
          'started': 1,
          'total': 1,
          'percent': 100,
          'boss': {'emoji': '🐲', 'name': 'Rồng Lửa', 'won': true},
          'status': 'done',
        },
      ],
    });
    expect(m.stages.single.bossWon, isTrue);
    final r = RunResult.fromJson({'kind': 'boss', 'won': true, 'hits': 5, 'hp': 5, 'reward': null});
    expect(r.won && r.reward == null, isTrue);
  });

  test('the league parses, nicknames only', () {
    final l = League.fromJson({
      'on': true,
      'fun': true,
      'grade': 2,
      'week': '2026-W52',
      'closes_at': '2026-12-27T14:00:00+00:00',
      'rules': {
        'daily_cap': 150,
        'group_size': 30,
        'prizes': {'1': 10, '2': 7, '3': 5},
        'close_hour': 21,
      },
      'me': {
        'name': 'Cáo Xanh 27',
        'emoji': '🦊',
        'tier': {'n': 1, 'code': 'bac', 'emoji': '🥈', 'name': 'Bạc'},
        'rank': 2,
        'points': 40,
        'size': 2,
        'top_percent': 100,
      },
      'board': [
        {'rank': 1, 'name': 'Cú Tím 11', 'emoji': '🦉', 'tier': '🥉', 'points': 60, 'me': false},
        {'rank': 2, 'name': 'Cáo Xanh 27', 'emoji': '🦊', 'tier': '🥈', 'points': 40, 'me': true},
      ],
      'last': null,
    });
    expect(l.myName, '🦊 Cáo Xanh 27');
    expect(l.myTier!.name, 'Bạc');
    expect(l.board.where((r) => r.me).single.points, 40);
    expect(l.prizes, [10, 7, 5]);
  });

  test('a small league board marks companions and last week', () {
    final l = League.fromJson({
      'on': true,
      'fun': true,
      'grade': 2,
      'week': '2026-W52',
      'closes_at': '2026-12-27T14:00:00+00:00',
      'rules': {
        'daily_cap': 150,
        'group_size': 30,
        'prizes': {'1': 10, '2': 7, '3': 5},
        'close_hour': 21,
        'min_real': 5,
        'beat_stars': 3,
        'promote_days': 3,
      },
      'bracket': 'lớp 2–3',
      'small': true,
      'real': 1,
      'last_week_points': 70,
      'me': {
        'name': 'Cáo Xanh 27',
        'emoji': '🦊',
        'tier': {'n': 0, 'code': 'dong', 'emoji': '🥉', 'name': 'Đồng'},
        'rank': 2,
        'points': 40,
        'days': 2,
        'size': 3,
        'top_percent': 67,
      },
      'board': [
        {
          'rank': 1,
          'name': 'Bạn của tuần trước',
          'emoji': '🙂',
          'tier': '',
          'points': 70,
          'me': false,
          'kind': 'past',
        },
        {
          'rank': 2,
          'name': 'Cáo Xanh 27',
          'emoji': '🦊',
          'tier': '🥉',
          'points': 40,
          'me': true,
          'kind': 'real',
        },
        {
          'rank': 3,
          'name': 'Rô-bốt Chăm Chỉ (bạn ảo)',
          'emoji': '🤖',
          'tier': '🤖',
          'points': 30,
          'me': false,
          'kind': 'bot',
        },
      ],
      'last': {
        'week': '2026-W51',
        'rank': 1,
        'size': 1,
        'points': 70,
        'tier_before': {'n': 0, 'code': 'dong', 'emoji': '🥉', 'name': 'Đồng'},
        'tier_after': {'n': 0, 'code': 'dong', 'emoji': '🥉', 'name': 'Đồng'},
        'stars': 4,
        'mode': 'self',
      },
    });
    expect(l.small && l.bracket == 'lớp 2–3' && l.lastWeekPoints == 70, isTrue);
    expect(l.board.where((r) => r.real).single.me, isTrue);
    expect(l.board.map((r) => r.kind), ['past', 'real', 'bot']);
    expect(l.myDays, 2);
    expect(l.last!.self && l.last!.stars == 4, isTrue);
  });

  test('mental sums are right for every grade', () {
    for (var g = 1; g <= 12; g++) {
      for (var i = 0; i < 200; i++) {
        final s = makeSum(g);
        final e = s.text
            .replaceAll('−', '-')
            .replaceAll('×', '*')
            .replaceAll(':', '/')
            .replaceAll('(', '')
            .replaceAll(')', '');
        if (e.endsWith('²')) {
          final n = int.parse(e.substring(0, e.length - 1));
          expect(s.answer, n * n);
          continue;
        }
        final m = RegExp(r'^(-?\d+) ([-+*/]) (-?\d+)$').firstMatch(e)!;
        final a = int.parse(m[1]!), b = int.parse(m[3]!);
        final want = switch (m[2]) {
          '+' => a + b,
          '-' => a - b,
          '*' => a * b,
          _ => a ~/ b,
        };
        expect(s.answer, want, reason: s.text);
        if (g <= 5) expect(s.answer, greaterThanOrEqualTo(0), reason: s.text);
      }
    }
  });
}

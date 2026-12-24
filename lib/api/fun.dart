// Games (backend app/learning/fun.py): daily quests, streak, weekly chest, the map with a boss per
// stage, "Giải nhanh 60 giây", mini-game cards and interests. Same data as the web app's lib/api.ts.

import 'habits.dart';
import 'models.dart';

class Quest {
  Quest.fromJson(Json j)
    : id = j['id'] as String,
      emoji = j['emoji'] as String,
      title = j['title'] as String,
      progress = j['progress'] as int,
      goal = j['goal'] as int,
      done = j['done'] as bool;
  final String id;
  final String emoji;
  final String title;
  final int progress;
  final int goal;
  final bool done;
}

class Interest {
  Interest.fromJson(Json j)
    : id = j['id'] as String,
      emoji = j['emoji'] as String,
      name = j['name'] as String;
  final String id;
  final String emoji;
  final String name;
}

class Exam {
  Exam.fromJson(Json j) : name = j['name'] as String, date = j['date'] as String, days = j['days'] as int;
  final String name;
  final String date;
  final int days;
}

class FunToday {
  FunToday.fromJson(Json j)
    : fun = j['fun'] as bool? ?? false,
      quests = [for (final q in j['quests'] as List) Quest.fromJson(q as Json)],
      bonusStars = (j['quests_bonus'] as Json)['stars'] as int,
      bonusReady = (j['quests_bonus'] as Json)['ready'] as bool,
      bonusClaimed = (j['quests_bonus'] as Json)['claimed'] as bool,
      streak = j['streak'] as int,
      chestNeed = (j['chest'] as Json)['need'] as int,
      chestHave = (j['chest'] as Json)['have'] as int,
      chestDays = [for (final d in (j['chest'] as Json)['days'] as List) (d as Json)['active'] as bool],
      chestStars = (j['chest'] as Json)['stars'] as int,
      chestReady = (j['chest'] as Json)['ready'] as bool,
      chestClaimed = (j['chest'] as Json)['claimed'] as bool,
      best = (j['best'] as Json? ?? {}).map((k, v) => MapEntry(k, (v as num).toInt())),
      exam = j['exam'] == null ? null : Exam.fromJson(j['exam'] as Json),
      interests = [for (final i in j['interests'] as List? ?? []) Interest.fromJson(i as Json)],
      review = j['review'] == null ? null : ReviewState.fromJson(j['review'] as Json),
      mistakesOpen = (j['mistakes'] as Json?)?['open'] as int? ?? 0,
      mistakesReady = (j['mistakes'] as Json?)?['ready'] as int? ?? 0,
      goal = j['goal'] == null ? null : Goal.fromJson(j['goal'] as Json),
      wear = wearFrom(j['wear']),
      balance = j['balance'] as int? ?? 0,
      examPlan = j['exam_plan'] as bool? ?? false;
  final bool fun;
  final List<Quest> quests;
  final int bonusStars;
  final bool bonusReady;
  final bool bonusClaimed;
  final int streak;
  final int chestNeed;
  final int chestHave;
  final List<bool> chestDays;
  final int chestStars;
  final bool chestReady;
  final bool chestClaimed;
  final Map<String, int> best;
  final Exam? exam;
  final List<Interest> interests;
  final ReviewState? review;
  final int mistakesOpen;
  final int mistakesReady;
  final Goal? goal;
  final Wear wear;
  final int balance;
  final bool examPlan;
}

class StageSkill {
  StageSkill.fromJson(Json j)
    : code = j['code'] as String,
      name = j['name'] as String,
      level = j['level'] as String;
  final String code;
  final String name;
  final String level;
}

class Stage {
  Stage.fromJson(Json j)
    : code = j['code'] as String,
      n = j['n'] as int,
      name = j['name'] as String,
      island = j['island'] as String,
      skills = [for (final s in j['skills'] as List) StageSkill.fromJson(s as Json)],
      strong = j['strong'] as int,
      total = j['total'] as int,
      percent = j['percent'] as int,
      bossEmoji = (j['boss'] as Json)['emoji'] as String,
      bossName = (j['boss'] as Json)['name'] as String,
      bossWon = (j['boss'] as Json)['won'] as bool,
      status = j['status'] as String;
  final String code;
  final int n;
  final String name;
  final String island;
  final List<StageSkill> skills;
  final int strong;
  final int total;
  final int percent;
  final String bossEmoji;
  final String bossName;
  final bool bossWon;

  /// done | current | open | upcoming
  final String status;
}

class FunMap {
  FunMap.fromJson(Json j)
    : grade = j['grade'] as int,
      stages = [for (final s in j['stages'] as List) Stage.fromJson(s as Json)];
  final int grade;
  final List<Stage> stages;
}

/// A boss or a 60-second round: ordinary practice items answered with the usual attempts call.
class GameRun {
  GameRun.fromJson(Json j)
    : run = j['run'] as String,
      items = [for (final i in j['items'] as List) Item.fromJson(i as Json)],
      seconds = j['seconds'] as int? ?? 0,
      best = j['best'] as int? ?? 0,
      hp = (j['boss'] as Json?)?['hp'] as int? ?? 0,
      lives = (j['boss'] as Json?)?['lives'] as int? ?? 3;
  final String run;
  final List<Item> items;
  final int seconds;
  final int best;
  final int hp;
  final int lives;
}

class RunResult {
  RunResult.fromJson(Json j)
    : kind = j['kind'] as String,
      score = (j['score'] as num? ?? 0).toInt(),
      mark = (j['score'] as num? ?? 0).toDouble(),
      best = (j['best'] as num? ?? 0).toInt(),
      bestMark = (j['best'] as num? ?? 0).toDouble(),
      total = j['total'] as int? ?? 0,
      right = j['right'] as int? ?? 0,
      fixed = [for (final f in j['fixed'] as List? ?? []) f as String],
      newBest = j['new_best'] as bool? ?? false,
      won = j['won'] as bool? ?? false,
      hits = j['hits'] as int? ?? 0,
      hp = j['hp'] as int? ?? 0,
      reward = j['reward'] == null ? null : Reward.fromJson(j['reward'] as Json);
  final String kind;
  final int score;

  /// A mock test's mark out of 10 (quarter points).
  final double mark;
  final int best;
  final double bestMark;
  final int total;
  final int right;

  /// Mistakes the round cleared from the notebook.
  final List<String> fixed;
  final bool newBest;
  final bool won;
  final int hits;
  final int hp;
  final Reward? reward;
}

class CardPair {
  CardPair(this.front, this.back, [this.grade]);
  CardPair.fromJson(Json j)
    : front = j['front'] as String,
      back = j['back'] as String,
      grade = j['grade'] as int?;
  final String front;
  final String back;
  final int? grade;
}

class ChallengeNotice {
  ChallengeNotice.fromJson(Json j)
    : kind = j['kind'] as String? ?? 'challenge',
      profileId = j['profile_id'] as String? ?? '',
      id = j['id'] as String,
      name = j['name'] as String,
      title = j['title'] as String,
      challenge = j['challenge'] as String;

  /// challenge: a homework set's promised reward; goal: the parent's star goal reached.
  final String kind;
  final String profileId;
  final String id;
  final String name;
  final String title;
  final String challenge;
}

// ---------------------------------------------------------------- Giải đấu tuần

class Tier {
  Tier.fromJson(Json j) : n = j['n'] as int, emoji = j['emoji'] as String, name = j['name'] as String;
  final int n;
  final String emoji;
  final String name;
}

class LeagueRow {
  LeagueRow.fromJson(Json j)
    : rank = j['rank'] as int,
      name = j['name'] as String,
      emoji = j['emoji'] as String,
      tier = j['tier'] as String,
      points = j['points'] as int,
      me = j['me'] as bool? ?? false,
      kind = j['kind'] as String? ?? 'real';
  final int rank;
  final String name;
  final String emoji;
  final String tier;
  final int points;
  final bool me;

  /// real: a learner; bot: a made-up companion on a small board; past: the learner's own last week.
  final String kind;
  bool get real => kind == 'real';
}

class LeagueLast {
  LeagueLast.fromJson(Json j)
    : week = j['week'] as String,
      rank = j['rank'] as int,
      size = j['size'] as int,
      points = j['points'] as int,
      before = Tier.fromJson(j['tier_before'] as Json),
      after = Tier.fromJson(j['tier_after'] as Json),
      stars = j['stars'] as int? ?? 0,
      mode = j['mode'] as String? ?? 'rank';
  final String week;
  final int rank;
  final int size;
  final int points;
  final Tier before;
  final Tier after;
  final int stars;

  /// rank: places in a group; self: a small group, against the learner's own last week.
  final String mode;
  bool get self => mode == 'self';
}

class League {
  League.fromJson(Json j)
    : on = j['on'] as bool? ?? false,
      fun = j['fun'] as bool? ?? false,
      grade = j['grade'] as int,
      closesAt = DateTime.parse(j['closes_at'] as String),
      dailyCap = (j['rules'] as Json)['daily_cap'] as int,
      closeHour = (j['rules'] as Json)['close_hour'] as int,
      prizes = [for (final v in ((j['rules'] as Json)['prizes'] as Json).values) v as int],
      minReal = (j['rules'] as Json)['min_real'] as int? ?? 5,
      beatStars = (j['rules'] as Json)['beat_stars'] as int? ?? 3,
      promoteDays = (j['rules'] as Json)['promote_days'] as int? ?? 3,
      bracket = j['bracket'] as String?,
      small = j['small'] as bool? ?? false,
      lastWeekPoints = j['last_week_points'] as int? ?? 0,
      me = j['me'] as Json?,
      board = [for (final r in j['board'] as List? ?? []) LeagueRow.fromJson(r as Json)],
      last = j['last'] == null ? null : LeagueLast.fromJson(j['last'] as Json);
  final bool on;
  final bool fun;
  final int grade;
  final DateTime closesAt;
  final int dailyCap;
  final int closeHour;
  final List<int> prizes;
  final int minReal;
  final int beatStars;
  final int promoteDays;
  final String? bracket;
  final bool small;
  final int lastWeekPoints;
  final Json? me;
  final List<LeagueRow> board;
  final LeagueLast? last;

  String get myName => '${me?['emoji'] ?? ''} ${me?['name'] ?? ''}';
  int get myRank => me?['rank'] as int? ?? 0;
  int get myPoints => me?['points'] as int? ?? 0;
  int get size => me?['size'] as int? ?? 0;
  int get topPercent => me?['top_percent'] as int? ?? 100;
  int get myDays => me?['days'] as int? ?? 0;
  Tier? get myTier => me == null ? null : Tier.fromJson(me!['tier'] as Json);
}

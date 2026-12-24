// Coming back every day (backend app/learning/habits.py, exam.py): Ôn 5 phút, the mistake notebook,
// reminders, the star shop, the parent's goal and the exam plan. Same data as the web app's lib/api.ts.

import 'models.dart';

class ReviewState {
  ReviewState.fromJson(Json j)
    : due = j['due'] as int? ?? 0,
      skills = [for (final s in j['skills'] as List? ?? []) (s as Json)['name'] as String],
      canStart = j['can_start'] as bool? ?? false,
      doneToday = j['done_today'] as bool? ?? false,
      questions = j['questions'] as int? ?? 5,
      stars = j['stars'] as int? ?? 2;
  final int due;
  final List<String> skills;
  final bool canStart;
  final bool doneToday;
  final int questions;
  final int stars;
}

/// A round of practice items (review, mistakes, a mock test), finished with finishRun.
class RoundRun {
  RoundRun.fromJson(Json j)
    : run = j['run'] as String,
      items = [for (final i in j['items'] as List) Item.fromJson(i as Json)],
      minutes = j['minutes'] as int?,
      note = j['note'] as String?;
  final String run;
  final List<Item> items;
  final int? minutes;
  final String? note;
}

class MistakeExample {
  MistakeExample.fromJson(Json j)
    : prompt = j['prompt'] as String,
      answer = j['answer'] as String?,
      solution = Solution.fromJson(j['solution'] as Json);
  final String prompt;
  final String? answer;
  final Solution solution;
}

class MistakeEntry {
  MistakeEntry.fromJson(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      subject = j['subject'] as String,
      times = j['times'] as int,
      streak = j['streak'] as int,
      need = j['need'] as int,
      ready = j['ready'] as bool,
      readyAt = DateTime.parse(j['ready_at'] as String),
      examples = [for (final e in j['examples'] as List? ?? []) MistakeExample.fromJson(e as Json)];
  final String id;
  final String name;
  final String subject;
  final int times;
  final int streak;
  final int need;
  final bool ready;
  final DateTime readyAt;
  final List<MistakeExample> examples;
}

class MistakeBook {
  MistakeBook.fromJson(Json j)
    : open = [for (final m in j['open'] as List) MistakeEntry.fromJson(m as Json)],
      fixed = [for (final m in j['fixed'] as List) MistakeEntry.fromJson(m as Json)],
      ready = j['ready'] as int,
      fixedWeek = j['fixed_week'] as int,
      need = j['need'] as int,
      stars = j['stars'] as int;
  final List<MistakeEntry> open;
  final List<MistakeEntry> fixed;
  final int ready;
  final int fixedWeek;
  final int need;
  final int stars;
}

class ShopItem {
  ShopItem.fromJson(Json j)
    : id = j['id'] as String,
      slot = j['slot'] as String,
      emoji = j['emoji'] as String,
      name = j['name'] as String,
      price = j['price'] as int,
      owned = j['owned'] as bool? ?? false,
      worn = j['worn'] as bool? ?? false;
  final String id;
  final String slot;
  final String emoji;
  final String name;
  final int price;
  final bool owned;
  final bool worn;
}

/// slot (hat | glasses | pet | thing | bg) → what the mascot wears.
typedef Wear = Map<String, ShopItem>;

Wear wearFrom(Object? j) => {
  for (final e in (j as Json? ?? {}).entries) e.key: ShopItem.fromJson(e.value as Json),
};

class Shop {
  Shop.fromJson(Json j)
    : stars = j['stars'] as int,
      balance = j['balance'] as int,
      wear = wearFrom(j['wear']),
      slots = [for (final s in j['slots'] as List) s as String],
      items = [for (final i in j['items'] as List) ShopItem.fromJson(i as Json)];
  final int stars;
  final int balance;
  final Wear wear;
  final List<String> slots;
  final List<ShopItem> items;
}

class Goal {
  Goal.fromJson(Json j)
    : id = j['id'] as String,
      title = j['title'] as String,
      target = j['target'] as int,
      have = j['have'] as int,
      doneAt = j['done_at'] as String?;
  final String id;
  final String title;
  final int target;
  final int have;
  final String? doneAt;
  bool get done => doneAt != null;
}

class Reminders {
  Reminders.fromJson(Json j)
    : on = j['on'] as bool? ?? false,
      time = j['time'] as String? ?? '19:00',
      items = [for (final r in j['items'] as List? ?? []) Reminder.fromJson(r as Json)];
  final bool on;
  final String time;
  final List<Reminder> items;
}

class Reminder {
  Reminder.fromJson(Json j)
    : id = j['id'] as String,
      at = DateTime.parse(j['at'] as String),
      title = j['title'] as String,
      body = j['body'] as String;
  final String id;
  final DateTime at;
  final String title;
  final String body;
}

class ExamWeek {
  ExamWeek.fromJson(Json j)
    : n = j['n'] as int,
      start = DateTime.parse(j['start'] as String),
      end = DateTime.parse(j['end'] as String),
      current = j['current'] as bool,
      kind = j['kind'] as String,
      title = j['title'] as String,
      skills = [
        for (final s in j['skills'] as List)
          (code: (s as Json)['code'] as String, name: s['name'] as String, level: s['level'] as String),
      ];
  final int n;
  final DateTime start;
  final DateTime end;
  final bool current;
  final String kind;
  final String title;
  final List<({String code, String name, String level})> skills;
}

class ExamPlan {
  ExamPlan.fromJson(Json j)
    : examName = (j['exam'] as Json)['name'] as String,
      examDate = DateTime.parse((j['exam'] as Json)['date'] as String),
      days = (j['exam'] as Json)['days'] as int,
      subjects = [for (final s in j['subjects'] as List) s as String],
      grades = [for (final g in (j['scope'] as Json)['grades'] as List) g as int],
      total = (j['scope'] as Json)['total'] as int,
      strong = (j['scope'] as Json)['strong'] as int,
      learning = (j['scope'] as Json)['learning'] as int,
      weak = (j['scope'] as Json)['weak'] as int,
      fresh = (j['scope'] as Json)['new'] as int,
      weeks = [for (final w in j['weeks'] as List) ExamWeek.fromJson(w as Json)],
      mockQuestions = (j['mock'] as Json)['questions'] as int,
      mockMinutes = (j['mock'] as Json)['minutes'] as int,
      mockStars = (j['mock'] as Json)['stars'] as int,
      note = (j['mock'] as Json)['note'] as String,
      mocks = [
        for (final m in j['mocks'] as List)
          (day: DateTime.parse((m as Json)['day'] as String), score: (m['score'] as num).toDouble()),
      ];
  final String examName;
  final DateTime examDate;
  final int days;
  final List<String> subjects;
  final List<int> grades;
  final int total;
  final int strong;
  final int learning;
  final int weak;
  final int fresh;
  final List<ExamWeek> weeks;
  final int mockQuestions;
  final int mockMinutes;
  final int mockStars;
  final String note;
  final List<({DateTime day, double score})> mocks;
}

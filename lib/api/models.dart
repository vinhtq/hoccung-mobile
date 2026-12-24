// JSON shapes of the hoccung-backend API (mirror of hoccung-frontend/src/lib/api.ts).

import '../widgets/geometry.dart';

typedef Json = Map<String, dynamic>;

List<T> _list<T>(Object? v, T Function(Json) f) => (v as List? ?? const []).map((e) => f(e as Json)).toList();

class Profile {
  Profile.fromJson(Json j)
    : id = j['id'] as String,
      displayName = j['display_name'] as String,
      birthYear = j['birth_year'] as int,
      age = j['age'] as int,
      grade = j['grade'] as int?,
      avatar = j['avatar'] as String? ?? 'owl',
      kidsMode = j['kids_mode'] as bool? ?? false,
      // The subjects for this learner's grade (the backend decides); all of them from an older server.
      subjects = j['subjects'] is List
          ? [for (final s in j['subjects'] as List) ?Subject.tryParse(s.toString())]
          : Subject.values,
      primary = j['school_level'] == 'primary',
      bookSeries = j['book_series'] as String? ?? 'kntt',
      funEffects = j['fun_effects'] as bool? ?? j['school_level'] == 'primary',
      leagueOn = j['league_on'] as bool? ?? false,
      stars = j['stars'] as int? ?? 0;

  final String id;
  final String displayName;
  final int birthYear;
  final int age;
  final int? grade;
  final String avatar;
  final bool kidsMode;
  final List<Subject> subjects;

  /// Lớp 1-5: Ngữ văn is called Tiếng Việt there.
  final bool primary;

  /// The textbook series of the learner's school: kntt, ctst or cd.
  final String bookSeries;

  /// Stars, confetti and stickers for right answers: on for lớp 1–5 unless a parent turned them off.
  final bool funEffects;

  /// Giải đấu tuần, turned on by a parent.
  final bool leagueOn;
  final int stars;
}

class Sticker {
  Sticker.fromJson(Json j)
    : id = j['id'] as String,
      emoji = j['emoji'] as String,
      name = j['name'] as String,
      count = j['count'] as int? ?? 1;
  final String id;
  final String emoji;
  final String name;
  final int count;
}

/// A star for a right answer; every few stars a sticker for the album.
class Reward {
  Reward.fromJson(Json j)
    : added = j['added'] as int? ?? 1,
      stars = j['stars'] as int? ?? 0,
      nextStickerIn = j['next_sticker_in'] as int? ?? 0,
      sticker = j['sticker'] == null ? null : Sticker.fromJson(j['sticker'] as Json),
      goalDone = (j['goal_done'] as Json?)?['title'] as String?,
      goalTarget = (j['goal_done'] as Json?)?['target'] as int?,
      fun = j['fun'] as bool? ?? false;
  final int added;

  /// This reward reached the parent's goal (its title and stars).
  final String? goalDone;
  final int? goalTarget;
  final int stars;
  final int nextStickerIn;
  final Sticker? sticker;

  /// Show the effects for this learner.
  final bool fun;
}

class Album {
  Album.fromJson(Json j)
    : fun = j['fun'] as bool? ?? false,
      stars = j['stars'] as int? ?? 0,
      nextStickerIn = j['next_sticker_in'] as int? ?? 0,
      starsPerSticker = j['stars_per_sticker'] as int? ?? 10,
      stickers = [for (final s in j['stickers'] as List) Sticker.fromJson(s as Json)];
  final bool fun;
  final int stars;
  final int nextStickerIn;
  final int starsPerSticker;
  final List<Sticker> stickers;
}

/// Textbook series a parent can pick (the backend's books.SERIES).
const bookSeriesNames = {'kntt': 'Kết nối tri thức', 'ctst': 'Chân trời sáng tạo', 'cd': 'Cánh diều'};

class BookSkill {
  BookSkill.fromJson(Json j)
    : code = j['code'] as String,
      name = j['name'] as String,
      level = j['level'] as String;
  final String code;
  final String name;
  final String level; // new | weak | ok | strong
}

class BookLesson {
  BookLesson.fromJson(Json j)
    : n = j['n'] as int,
      name = j['name'] as String,
      skills = [for (final s in j['skills'] as List) BookSkill.fromJson(s as Json)];
  final int n;
  final String name;
  final List<BookSkill> skills;
}

class BookChapter {
  BookChapter.fromJson(Json j)
    : code = j['code'] as String,
      n = j['n'] as int,
      name = j['name'] as String,
      status = j['status'] as String,
      lessons = [for (final l in j['lessons'] as List) BookLesson.fromJson(l as Json)];
  final String code;
  final int n;
  final String name;
  final String status; // done | current | upcoming
  final List<BookLesson> lessons;
}

/// The learner's textbook for one subject, and the chapter and lesson the class is on now.
class Book {
  Book.fromJson(Json j)
    : seriesName = j['series_name'] as String,
      grade = j['grade'] as int,
      week = j['week'] as int,
      picked = j['picked'] as bool? ?? false,
      currentChapter = (j['current'] as Json?)?['chapter'] as String?,
      currentLesson = (j['current'] as Json?)?['lesson'] as int?,
      chapters = [for (final c in j['chapters'] as List) BookChapter.fromJson(c as Json)];
  final String seriesName;
  final int grade;
  final int week;
  final bool picked; // the learner or a parent said where the class is (else: the calendar)
  final String? currentChapter;
  final int? currentLesson;
  final List<BookChapter> chapters;

  BookChapter? get chapter => chapters.where((c) => c.code == currentChapter).firstOrNull;
  BookLesson? get lesson => chapter?.lessons.where((l) => l.n == currentLesson).firstOrNull;
}

class Me {
  Me.fromJson(Json j)
    : userId = (j['user'] as Json)['id'] as String,
      email = (j['user'] as Json)['email'] as String,
      role = (j['user'] as Json)['role'] as String,
      hasPassword = (j['user'] as Json)['has_password'] as bool? ?? false,
      familyStatus = (j['family'] as Json)['status'] as String,
      trialEndsAt = _date((j['family'] as Json)['trial_ends_at']),
      profiles = _list(j['profiles'], Profile.fromJson),
      activeProfileId = j['active_profile_id'] as String?;

  final String userId;
  final String email;
  final String role;
  final bool hasPassword;
  final String familyStatus;
  final DateTime? trialEndsAt;
  final List<Profile> profiles;
  final String? activeProfileId;

  Profile? get activeProfile {
    for (final p in profiles) {
      if (p.id == activeProfileId) return p;
    }
    return null;
  }
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

enum Subject {
  math('Toán', 'Đại số, hình học, giải tích', 0xFF4F46E5, 0xFFEEF2FF, '∑'),
  physics('Vật lí', 'Chuyển động, điện, sóng', 0xFF0E7490, 0xFFECFEFF, '⚡'),
  chemistry('Hóa học', 'Phương trình, mol, cấu tạo', 0xFF15803D, 0xFFF0FDF4, '⚗'),
  english('Tiếng Anh', 'Ngữ pháp, từ vựng, viết', 0xFFC2410C, 0xFFFFF7ED, 'Aa'),
  literature('Ngữ văn', 'Đọc hiểu, viết, nghị luận', 0xFFBE123C, 0xFFFFF1F2, '✎'),
  programming('Lập trình', 'Python cơ bản', 0xFF7C3AED, 0xFFF5F3FF, '</>');

  const Subject(this.label, this.hint, this.color, this.bg, this.icon);
  final String label;
  final String hint;
  final int color;
  final int bg;
  final String icon;

  static Subject parse(String s) => tryParse(s) ?? Subject.math;
  static Subject? tryParse(String s) => Subject.values.where((v) => v.name == s).firstOrNull;

  /// The name a learner sees: in primary school (lớp 1-5) Ngữ văn is Tiếng Việt.
  String labelFor(Profile? p) => this == literature && (p?.primary ?? false) ? 'Tiếng Việt' : label;
  String hintFor(Profile? p) => this == literature && (p?.primary ?? false)
      ? 'Đọc, viết, chính tả'
      : this == math && (p?.primary ?? false)
      ? 'Số, phép tính, hình học'
      : hint;
}

class Budget {
  Budget.fromJson(Json j)
    : fullUsed = j['full_used'] as int,
      fullLimit = j['full_limit'] as int,
      saverUsed = j['saver_used'] as int,
      saverLimit = j['saver_limit'] as int,
      tier = j['tier'] as String?;

  final int fullUsed;
  final int fullLimit;
  final int saverUsed;
  final int saverLimit;

  /// "full" | "saver" | null (no turns left today)
  final String? tier;
}

class Conversation {
  Conversation.fromJson(Json j)
    : id = j['id'] as String,
      subject = Subject.parse(j['subject'] as String),
      itemId = j['item_id'] as String?,
      title = j['title'] as String?,
      updatedAt = j['updated_at'] as String?;

  Conversation._(this.id, this.subject, this.itemId, this.title, this.updatedAt);

  final String id;
  final Subject subject;
  final String? itemId;
  final String? title;

  /// ISO time of the last message; the cursor for the next page of the list.
  final String? updatedAt;

  Conversation withTitle(String t) => Conversation._(id, subject, itemId, t, updatedAt);
}

class ToolState {
  ToolState(this.name, this.label, this.status, this.output);
  final String name;
  final String label;

  /// "running" | "done"
  final String status;
  final String? output;
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.tools = const [],
    this.reportedWrong = false,
    this.live = false,
  });

  ChatMessage.fromJson(Json j)
    : id = j['id'] as String,
      role = j['role'] as String,
      content = j['content'] as String,
      tools = _list(j['tools'], (t) => ToolState(t['name'] as String, '', 'done', t['output'] as String?)),
      reportedWrong = j['reported_wrong'] as bool? ?? false,
      live = false;

  String id;
  final String role;
  String content;
  List<ToolState> tools;
  bool reportedWrong;

  /// The reply being streamed in.
  bool live;

  bool get isUser => role == 'user';
}

// ---------------------------------------------------------------- practice

class ItemState {
  ItemState.fromJson(Json j)
    : tries = j['tries'] as int? ?? 0,
      solved = j['solved'] as bool? ?? false,
      done = j['done'] as bool? ?? false,
      lastFeedback = j['last_feedback'] as String?,
      lastAnswer = j['last_answer'] as String?;

  final int tries;
  final bool solved;
  final bool done;
  final String? lastFeedback;
  final String? lastAnswer;
}

class Solution {
  Solution.fromJson(Json j)
    : display = j['display'] as String?,
      tex = j['tex'] as String?,
      explain = j['explain'] as String?;

  final String? display;
  final String? tex;
  final String? explain;
}

class Item {
  Item.fromJson(Json j)
    : id = j['id'] as String,
      subject = Subject.parse(j['subject'] as String),
      skill = j['skill'] as String,
      skillName = j['skill_name'] as String,
      kind = j['kind'] as String,
      prompt = j['prompt'] as String,
      choices = (j['choices'] as List?)?.cast<String>(),
      answerFormat = j['answer_format'] as String?,
      units = (j['units'] as List?)?.cast<String>(),
      steps = j['steps'] as bool? ?? false,
      reason = j['reason'] as String?,
      figure = figureFromJson(j['figure']),
      keys = [
        for (final k in (j['keys'] as List? ?? const []).cast<Json>())
          (label: k['label'] as String, insert: k['insert'] as String?),
      ],
      state = j['state'] == null ? null : ItemState.fromJson(j['state'] as Json),
      solution = j['solution'] == null ? null : Solution.fromJson(j['solution'] as Json);

  final String id;
  final Subject subject;
  final String skill;
  final String skillName;

  /// number | expression | set | pair | inequality | choice | quantity | text
  final String kind;
  final String prompt;
  final List<String>? choices;
  final String? answerFormat;
  final List<String>? units;
  final bool steps;

  /// weak | current | review
  final String? reason;

  /// The picture the question is about: a [GeometrySpec] or [ClockSpec] (see widgets/geometry.dart).
  final Object? figure;

  /// Keys the answer needs beyond the digits ("giờ", "phút" for a clock, "cm²", ":"), from the
  /// server; the maths keyboard adds the ones its pad lacks.
  final List<({String label, String? insert})> keys;
  final ItemState? state;
  final Solution? solution;
}

class Mastery {
  Mastery.fromJson(Json j)
    : skill = j['skill'] as String,
      level = j['level'] as String,
      levelName = j['level_name'] as String,
      attempts = j['attempts'] as int,
      correct = j['correct'] as int,
      dueAt = _date(j['due_at']);

  final String skill;

  /// new | weak | learning | strong
  final String level;
  final String levelName;
  final int attempts;
  final int correct;
  final DateTime? dueAt;
}

/// The grader's answer to an attempt. `invalid`: the answer could not be read (no try used).
class AttemptResult {
  AttemptResult.fromJson(Json j)
    : invalid = j['status'] == 'invalid',
      feedback = j['feedback'] as String? ?? '',
      correct = j['correct'] as bool? ?? false,
      errorStep = j['error_step'] as int?,
      tries = j['tries'] as int? ?? 0,
      done = j['done'] as bool? ?? false,
      mastery = j['mastery'] == null ? null : Mastery.fromJson(j['mastery'] as Json),
      solution = j['solution'] == null ? null : Solution.fromJson(j['solution'] as Json),
      reward = j['reward'] == null ? null : Reward.fromJson(j['reward'] as Json),
      challengeDone = (j['challenge_done'] as Json?)?['challenge'] as String?,
      mistakeStreak = (j['mistake'] as Json?)?['streak'] as int?,
      mistakeNeed = (j['mistake'] as Json?)?['need'] as int?,
      mistakeFixed = (j['mistake'] as Json?)?['fixed'] == true
          ? (j['mistake'] as Json)['name'] as String? ?? ''
          : null;

  final bool invalid;
  final String feedback;
  final bool correct;
  final int? errorStep;
  final int tries;
  final bool done;
  final Mastery? mastery;
  final Solution? solution;
  final Reward? reward;

  /// This answer finished a parent's challenge set: the promised reward.
  final String? challengeDone;

  /// The mistake notebook: right in a row so far out of the need; the topic's name once fixed.
  final int? mistakeStreak;
  final int? mistakeNeed;
  final String? mistakeFixed;
}

class SkillProgress {
  SkillProgress.fromJson(Json j)
    : code = j['code'] as String,
      grade = j['grade'] as int,
      name = j['name'] as String,
      level = j['level'] as String,
      attempts = j['attempts'] as int? ?? 0,
      correct = j['correct'] as int? ?? 0,
      dueAt = _date(j['due_at']);

  final String code;
  final int grade;
  final String name;
  final String level;
  final int attempts;
  final int correct;
  final DateTime? dueAt;
}

class NextStep {
  NextStep.fromJson(Json j)
    : skill = j['skill'] as String,
      name = j['name'] as String,
      reason = j['reason'] as String;

  final String skill;
  final String name;
  final String reason;
}

class Progress {
  Progress.fromJson(Json j)
    : grade = j['grade'] as int,
      levels = (j['levels'] as Json).map((k, v) => MapEntry(k, v as int)),
      skills = _list(j['skills'], SkillProgress.fromJson),
      nextSteps = _list(j['next_steps'], NextStep.fromJson);

  final int grade;
  final Map<String, int> levels;
  final List<SkillProgress> skills;
  final List<NextStep> nextSteps;
}

const reasonText = {'weak': 'Luyện chỗ còn yếu', 'current': 'Bài đang học', 'review': 'Ôn lại cho nhớ lâu'};

/// Level name, text colour, background.
const levelStyle = {
  'new': ('Chưa học', 0xFF8A879B, 0xFFF1F0F5),
  'weak': ('Cần luyện', 0xFFB42318, 0xFFFEE4E2),
  'learning': ('Đang tiến bộ', 0xFF92400E, 0xFFFEF3C7),
  'strong': ('Vững', 0xFF15803D, 0xFFDCFCE7),
};

// ------------------------------------------------------------ handwriting and homework

/// What the AI read from the writing pad; the learner checks it before "Nộp".
class InkReading {
  InkReading.fromJson(Json j)
    : text = j['text'] as String? ?? '',
      tex = j['tex'] as String? ?? '',
      unreadable = j['unreadable'] as bool? ?? true;

  final String text;
  final String tex;
  final bool unreadable;
}

class HomeworkSummary {
  HomeworkSummary.fromJson(Json j)
    : id = j['id'] as String,
      title = j['title'] as String,
      subject = Subject.parse(j['subject'] as String),
      createdBy = j['created_by'] as String? ?? 'learner',
      dueAt = _date(j['due_at']),
      total = j['total'] as int,
      done = j['done'] as int,
      solved = j['solved'] as int,
      status = j['status'] as String,
      createdAt = _date(j['created_at']),
      finishedAt = _date(j['finished_at']),
      archived = j['archived'] as bool? ?? false,
      challenge = j['challenge'] as String?,
      challengeDone = j['challenge_done'] as bool? ?? false;

  final String id;
  final String title;
  final Subject subject;

  /// A parent's challenge: what the learner gets for finishing the set.
  final String? challenge;
  final bool challengeDone;

  /// learner | parent
  final String createdBy;
  final DateTime? dueAt;
  final int total;
  final int done;
  final int solved;

  /// open | done | overdue
  final String status;
  final DateTime? createdAt;

  /// When the last question was answered, for a finished set (from the list only).
  final DateTime? finishedAt;

  /// Finished more than 30 days ago: shown under "Lưu trữ".
  final bool archived;
}

class Homework extends HomeworkSummary {
  Homework.fromJson(super.j) : items = _list(j['items'], Item.fromJson), super.fromJson();

  final List<Item> items;
}

/// One answer box read from a photographed worksheet page.
class SheetAnswer {
  SheetAnswer.fromJson(Json j)
    : number = j['number'] as int,
      itemId = j['item_id'] as String,
      kind = j['kind'] as String,
      read = j['read'] as String? ?? '',
      answer = j['answer'] as String? ?? '',
      steps = (j['steps'] as List? ?? const []).cast<String>(),
      blank = j['blank'] as bool? ?? false;

  final int number;
  final String itemId;
  final String kind;

  /// What was written (a letter for multiple choice).
  final String read;

  /// What to submit (the choice index for multiple choice).
  final String answer;
  final List<String> steps;
  final bool blank;
}

class SheetReading {
  SheetReading.fromJson(Json j)
    : answers = _list(j['answers'], SheetAnswer.fromJson),
      sheetVisible = j['sheet_visible'] as bool? ?? false,
      hasCode = j['sheet_code'] != null;

  final List<SheetAnswer> answers;
  final bool sheetVisible;
  final bool hasCode;
}

/// One thing to do now, for the chat's start screen (GET /learning/today).
class TodaySuggestion {
  TodaySuggestion.fromJson(Json j)
    : kind = j['kind'] as String,
      subject = Subject.tryParse(j['subject'] as String? ?? '') ?? Subject.math,
      label = j['label'] as String,
      prompt = j['prompt'] as String?,
      homeworkId = j['homework_id'] as String?,
      overdue = j['overdue'] as bool? ?? false;

  final String kind; // homework | weak | review | current
  final Subject subject;
  final String label;
  final String? prompt; // what the learner "says" to the tutor when they tap it
  final String? homeworkId;
  final bool overdue;
}

class Today {
  Today.fromJson(Json j)
    : returning = j['returning'] as bool? ?? false,
      suggestions = [
        for (final s in j['suggestions'] as List? ?? const []) TodaySuggestion.fromJson(s as Json),
      ];

  final bool returning;
  final List<TodaySuggestion> suggestions;
}

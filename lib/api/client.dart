import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'fun.dart';
import 'habits.dart';
import 'models.dart';

class ApiError implements Exception {
  ApiError(this.status, this.code);
  final int status;
  final String code;

  @override
  String toString() => 'ApiError($status, $code)';
}

/// Vietnamese text for the backend's error codes (same table as the web app).
const _errorText = {
  'not_logged_in': 'Bạn cần đăng nhập lại.',
  'session_expired': 'Phiên đăng nhập đã hết hạn. Đăng nhập lại nhé.',
  'link_used_or_invalid': 'Liên kết này không dùng được nữa (đã dùng hoặc không đúng).',
  'link_expired': 'Liên kết đã quá 15 phút. Gửi liên kết mới nhé.',
  'too_many_links': 'Bạn đã yêu cầu quá nhiều liên kết. Thử lại sau ít phút.',
  'wrong_email_or_password': 'Email hoặc mật khẩu chưa đúng.',
  'too_many_attempts': 'Bạn đã thử sai nhiều lần. Đợi 15 phút, hoặc đăng nhập bằng liên kết qua email.',
  'email_taken': 'Email này đã có tài khoản. Đăng nhập, hoặc gửi liên kết đăng nhập qua email.',
  'wrong_current_password': 'Mật khẩu hiện tại chưa đúng.',
  'out_of_ai_turns': 'Hôm nay đã hết lượt hỏi Học cùng. Bạn vẫn luyện tập được; lượt mới mở lúc 6:00 sáng.',
  'plan_inactive': 'Gói học đang tạm dừng. Nhờ phụ huynh mở lại nhé.',
  'ai_unavailable': 'Học cùng đang bận một chút. Bạn thử gửi lại nhé.',
  'too_many_profiles': 'Một gia đình có tối đa 6 hồ sơ.',
  'generator_busy': 'Máy đang tạo câu hỏi hơi lâu. Bạn thử lại nhé.',
  'item_hidden': 'Câu này đã được báo sai và đang chờ kiểm tra. Mình chuyển sang câu khác nhé.',
  'item_not_found': 'Không tìm thấy câu hỏi này.',
  'skill_not_found': 'Không tìm thấy kỹ năng này.',
  'subject_not_ready': 'Môn này chưa có phần luyện tập.',
  'profile_not_found': 'Không tìm thấy hồ sơ này.',
  'no_active_profile': 'Chọn người học trước nhé.',
  'out_of_ink_reads':
      'Hôm nay đã dùng hết lượt đọc chữ viết tay. Bạn gõ bằng bàn phím nhé; lượt mới mở lúc 6:00 sáng.',
  'out_of_sheet_scans': 'Hôm nay đã chụp đủ số trang được đọc. Lượt mới mở lúc 6:00 sáng.',
  'wrong_sheet': 'Trang này không thuộc bài tập đang mở. Kiểm tra lại phiếu và chụp lại nhé.',
  'image_invalid': 'Ảnh này không mở được. Chụp lại nhé.',
  'image_too_large': 'Ảnh quá lớn. Chụp lại, hoặc chọn ảnh nhỏ hơn nhé.',
  'homework_not_found': 'Không tìm thấy bài tập này.',
  'parent_homework': 'Bài này do bố mẹ giao nên chỉ bố mẹ xoá được.',
  'homework_item_not_found': 'Câu này không thuộc bài tập đang mở.',
  'network':
      'Mạng đang chập chờn: Học cùng đã thử gửi 3 lần mà chưa được. Kiểm tra Wi-Fi rồi bấm «Gửi lại» nhé.',
  'timeout': 'Máy chủ trả lời lâu quá. Bạn bấm «Gửi lại» nhé.',
  'server_unreachable':
      'Chưa kết nối được tới Học cùng (máy chủ đang khởi động lại). Đợi vài giây rồi bấm «Gửi lại».',
};

/// Errors worth another try: the request never reached the server (a dropped or stale
/// connection), or the gateway could not reach it (502/504, e.g. while it restarts).
bool _retryable(Object e) =>
    e is http.ClientException || (e is ApiError && (e.status == 502 || e.status == 504));

String errorText(Object e) {
  if (e is ApiError) return _errorText[e.code] ?? 'Có lỗi xảy ra. Bạn thử lại nhé.';
  // The short code helps tell a dropped connection from a bug when a learner sends a screenshot.
  final kind = e is http.ClientException ? 'mạng' : e.runtimeType.toString();
  return 'Không kết nối được. Kiểm tra mạng rồi thử lại nhé. (mã: $kind)';
}

/// Calls to hoccung-backend. The app logs in with a bearer token (header X-Hoccung-Client: app),
/// never with cookies.
class ApiClient {
  ApiClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;
  String? token;

  Map<String, String> _headers({bool json = true}) => {
    if (json) 'Content-Type': 'application/json',
    'X-Hoccung-Client': 'app',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Uri _uri(String path) => Uri.parse('${AppConfig.apiUrl}/v1$path');

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    http.Request request() {
      final req = http.Request(method, _uri(path))..headers.addAll(_headers());
      if (body != null) req.body = jsonEncode(body);
      return req;
    }

    final res = await _retry('$method $path', () async {
      final r = await http.Response.fromStream(
        await _http.send(request()).timeout(const Duration(seconds: 60)),
      );
      if (r.statusCode == 502 || r.statusCode == 504) throw ApiError(r.statusCode, 'http_${r.statusCode}');
      return r;
    });
    if (res.statusCode >= 400) throw _error(res.statusCode, res.body);
    return res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
  }

  /// Up to 3 tries, 0.5 s then 1.5 s apart, for errors where the request never reached the
  /// server. After that the caller shows a «Gửi lại» message and the error is reported (below).
  Future<T> _retry<T>(String where, Future<T> Function() attempt) async {
    for (var i = 1; ; i++) {
      try {
        final r = await attempt();
        if (_pending.isNotEmpty && !where.contains('/client-errors')) unawaited(_flushErrors());
        return r;
      } on TimeoutException {
        _queueError(where, 'timeout', i);
        throw ApiError(0, 'timeout');
      } catch (e) {
        if (!_retryable(e)) rethrow;
        if (i >= 3) {
          final code = e is ApiError ? e.code : 'network';
          _queueError(where, code, i, e is http.ClientException ? e.message : null);
          throw ApiError(0, e is ApiError ? 'server_unreachable' : 'network');
        }
        await Future<void>.delayed(Duration(milliseconds: i == 1 ? 500 : 1500));
      }
    }
  }

  // Errors after the retries wait here and are sent with the next call that gets through.
  final _pending = <Json>[];

  void _queueError(String where, String code, int attempts, [String? detail]) {
    if (_pending.length >= 20) _pending.removeAt(0);
    _pending.add({
      'platform': defaultTargetPlatform == TargetPlatform.android ? 'android' : 'ios',
      'app_version': AppConfig.build,
      'where': where.replaceAll(RegExp(r'[0-9a-f]{32}'), ':id'),
      'code': code,
      'detail': ?(detail == null ? null : (detail.length > 300 ? detail.substring(0, 300) : detail)),
      'attempts': attempts,
      'happened_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _flushErrors() async {
    if (token == null || _pending.isEmpty) return;
    final batch = List.of(_pending);
    _pending.clear();
    try {
      final req = http.Request('POST', _uri('/client-errors'))
        ..headers.addAll(_headers())
        ..body = jsonEncode(batch);
      await (await _http.send(req).timeout(const Duration(seconds: 20))).stream.drain<void>();
    } catch (_) {
      _pending.insertAll(0, batch.take(20 - _pending.length)); // next time
    }
  }

  ApiError _error(int status, String body) {
    var code = 'http_$status';
    try {
      final j = jsonDecode(body);
      if (j is Map && j['detail'] is String) code = j['detail'] as String;
    } catch (_) {
      // not JSON
    }
    return ApiError(status, code);
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body);

  // ------------------------------------------------------------ account

  /// Login answers carry the session `token` (app only) next to the account.
  Future<(String, Me)> _login(String path, Object body) async {
    final j = await post(path, body) as Json;
    return (j['token'] as String, Me.fromJson(j));
  }

  Future<(String, Me)> login(String email, String password) =>
      _login('/auth/login', {'email': email, 'password': password});

  Future<(String, Me)> register(String email, String password) =>
      _login('/auth/register', {'email': email, 'password': password});

  Future<(String, Me)> verifyLink(String linkToken) => _login('/auth/verify', {'token': linkToken});

  /// Sends the sign-in email. Its link opens the app. In development the answer has `dev_link`.
  Future<Json> requestLink(String email) async =>
      await post('/auth/magic-link', {'email': email, 'app': true}) as Json;

  Future<void> logout() => post('/auth/logout');
  Future<Me> me() async => Me.fromJson(await get('/me') as Json);
  Future<void> setPassword(String password, {String? current}) =>
      post('/auth/password', {'password': password, 'current_password': current});

  Future<Profile> createProfile(String name, int birthYear, int? grade, String bookSeries) async =>
      Profile.fromJson(
        await post('/profiles', {
          'display_name': name,
          'birth_year': birthYear,
          'grade': grade,
          'book_series': bookSeries,
        }) as Json,
      );

  /// [funEffects] is sent only when the parent changed it: left alone it follows the grade.
  Future<Profile> updateProfile(
    String id,
    String name,
    int birthYear,
    int? grade,
    String bookSeries, {
    bool? funEffects,
  }) async => Profile.fromJson(
    await _send('PATCH', '/profiles/$id', {
      'display_name': name,
      'birth_year': birthYear,
      'grade': grade,
      'book_series': bookSeries,
      'fun_effects': ?funEffects,
    }) as Json,
  );

  /// Deletes the learner (the screen asks to confirm). A soft delete: the server keeps the data.
  Future<void> deleteProfile(String id) => _send('DELETE', '/profiles/$id');

  /// Push notifications (backend app/account/push.py): this device's FCM token for the family.
  Future<void> addPushDevice(String token, String platform) =>
      _send('POST', '/push/devices', {'token': token, 'platform': platform});
  Future<void> removePushDevice(String token) => _send('POST', '/push/devices/remove', {'token': token});
  Future<void> activateProfile(String id) => post('/profiles/$id/activate');
  Future<void> deactivateProfile() => post('/profiles/deactivate');

  // ------------------------------------------------------------ chat

  Future<Budget> budget() async => Budget.fromJson(await get('/budget') as Json);
  Future<Album> rewards() async => Album.fromJson(await get('/rewards') as Json);

  /// Recent chats, newest first, [conversationPage] at a time; pass the last one's
  /// updatedAt as [before] for the next page.
  Future<List<Conversation>> conversations({String? before}) async {
    final q = before == null ? '' : '?before=${Uri.encodeQueryComponent(before)}';
    return (await get('/conversations$q') as List).map((e) => Conversation.fromJson(e as Json)).toList();
  }

  static const conversationPage = 20;

  Future<void> deleteConversation(String id) => _send('DELETE', '/conversations/$id');
  Future<(Conversation, List<ChatMessage>)> conversation(String id) async {
    final j = await get('/conversations/$id') as Json;
    return (
      Conversation.fromJson(j),
      (j['messages'] as List).map((e) => ChatMessage.fromJson(e as Json)).toList(),
    );
  }

  Future<Conversation> createConversation(Subject s) async =>
      Conversation.fromJson(await post('/conversations', {'subject': s.name}) as Json);
  Future<void> reportMessage(String id) => post('/messages/$id/report');

  /// A message read aloud by the server voice, as MP3. Throws ApiError (429 out_of_speech_reads
  /// when the daily reads are used up, 503 when there is no voice); the app then reads it itself.
  Future<Uint8List> speech(List<(String, String)> parts) async {
    final req = http.Request('POST', _uri('/speech'))
      ..headers.addAll(_headers())
      ..body = jsonEncode({
        'parts': [
          for (final (lang, text) in parts) {'lang': lang, 'text': text},
        ],
      });
    final res = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 45)));
    if (res.statusCode >= 400) throw _error(res.statusCode, res.body);
    return res.bodyBytes;
  }

  /// Sends a learner message; the reply arrives as Server-Sent Events (start, delta, tool, done, error).
  Stream<Json> streamMessage(String conversationId, String text) =>
      _events('/conversations/$conversationId/messages', {'text': text});

  /// The tutor's first message in a new session (same events). Empty when the session already has
  /// messages or no AI turns are left.
  Stream<Json> streamOpening(String conversationId) => _events('/conversations/$conversationId/start', null);

  Stream<Json> _events(String path, Json? body) async* {
    http.Request request() {
      final req = http.Request('POST', _uri(path))
        ..headers.addAll({..._headers(), 'Accept': 'text/event-stream'});
      if (body != null) req.body = jsonEncode(body);
      return req;
    }

    // Only the connection is retried, never a reply that had started: the message did not reach
    // the server, so no AI turn was used.
    final res = await _retry('chat $path', () async {
      final r = await _http.send(request()).timeout(const Duration(seconds: 60));
      if (r.statusCode == 502 || r.statusCode == 504) {
        await r.stream.drain<void>();
        throw ApiError(r.statusCode, 'http_${r.statusCode}');
      }
      return r;
    });
    if (res.statusCode >= 400) {
      throw _error(res.statusCode, await res.stream.bytesToString());
    }
    if (res.statusCode == 204) return;
    var buffer = '';
    await for (final chunk in res.stream.transform(utf8.decoder)) {
      buffer += chunk.replaceAll('\r\n', '\n');
      var sep = buffer.indexOf('\n\n');
      while (sep >= 0) {
        final block = buffer.substring(0, sep);
        buffer = buffer.substring(sep + 2);
        for (final line in block.split('\n')) {
          if (line.startsWith('data: ')) yield jsonDecode(line.substring(6)) as Json;
        }
        sep = buffer.indexOf('\n\n');
      }
    }
  }

  // ------------------------------------------------------------ practice (graded, no AI turns)

  Future<Item> nextItem({String? skill, Subject subject = Subject.math}) async =>
      Item.fromJson(await post('/practice/next', {'skill': skill, 'subject': subject.name}) as Json);

  Future<AttemptResult> answer(
    String itemId,
    String answer,
    List<String> steps,
    int timeMs, {
    String? homeworkId,
  }) async => AttemptResult.fromJson(
    await post('/items/$itemId/attempts', {
      'answer': answer,
      'steps': steps,
      'time_ms': timeMs,
      'homework_id': ?homeworkId,
    }) as Json,
  );

  /// Read the writing pad (a PNG of the strokes). Doesn't grade and doesn't use AI turns.
  Future<InkReading> readInk(String itemId, Uint8List png, {bool step = false}) async => InkReading.fromJson(
    await post('/items/$itemId/ink', {'image': base64Encode(png), 'target': step ? 'step' : 'answer'})
        as Json,
  );

  Future<Conversation> askTutor(String itemId) async =>
      Conversation.fromJson(await post('/items/$itemId/ask') as Json);
  Future<void> reportItem(String itemId) => post('/items/$itemId/report');

  // ------------------------------------------------------------ homework and worksheets

  Future<List<HomeworkSummary>> homeworkList() async =>
      (await get('/homework') as List).map((e) => HomeworkSummary.fromJson(e as Json)).toList();

  /// The list with a tab (all | open | overdue | done | archived), a search, counts per tab and pages.
  Future<({List<HomeworkSummary> items, Map<String, int> counts, int? next})> browseHomework({
    required String view,
    String q = '',
    int offset = 0,
    int limit = 20,
  }) async {
    final query = Uri(queryParameters: {'view': view, 'q': q, 'offset': '$offset', 'limit': '$limit'}).query;
    final j = await get('/homework/browse?$query') as Json;
    return (
      items: (j['items'] as List).map((e) => HomeworkSummary.fromJson(e as Json)).toList(),
      counts: (j['counts'] as Json).map((k, v) => MapEntry(k, v as int)),
      next: j['next_offset'] as int?,
    );
  }

  Future<Homework> homework(String id) async => Homework.fromJson(await get('/homework/$id') as Json);
  Future<void> deleteHomework(String id) => _send('DELETE', '/homework/$id');

  /// A worksheet. No [skills]: Học cùng picks by progress; 1–6 skills: only those topics, split
  /// evenly. [difficulty]: auto | easy | medium | hard | mixed (easy → hard in each topic).
  Future<Homework> createHomework({
    int count = 6,
    String? skill,
    List<String> skills = const [],
    String difficulty = 'auto',
    Subject subject = Subject.math,
  }) async => Homework.fromJson(
    await post('/homework', {
      'count': count,
      'subject': subject.name,
      'skill': ?skill,
      'skills': skills,
      'difficulty': difficulty,
    }) as Json,
  );

  /// The subject's skills (topics), for picking worksheet topics when there is no textbook data.
  Future<List<({String code, String name, int grade})>> skills({Subject subject = Subject.math}) async {
    final j = await get('/learning/skills?subject=${subject.name}') as Json;
    return [
      for (final s in j['skills'] as List)
        (code: (s as Json)['code'] as String, name: s['name'] as String, grade: s['grade'] as int),
    ];
  }

  /// Read the answers on one photographed worksheet page (JPEG or PNG). Nothing is graded.
  Future<SheetReading> scanSheet(String homeworkId, Uint8List image) async =>
      SheetReading.fromJson(await post('/homework/$homeworkId/scan', {'image': base64Encode(image)}) as Json);

  Future<Today> today() async => Today.fromJson(await get('/learning/today') as Json);

  // ------------------------------------------------------------ games (fun.dart)

  Future<FunToday> funToday() async => FunToday.fromJson(await get('/fun/today') as Json);
  Future<(Reward, FunToday)> funClaim(String what) async {
    final j = await post('/fun/claim', {'what': what}) as Json;
    return (Reward.fromJson(j['reward'] as Json), FunToday.fromJson(j['today'] as Json));
  }

  Future<FunMap> funMap(Subject s) async => FunMap.fromJson(await get('/fun/map?subject=${s.name}') as Json);
  Future<GameRun> startBoss(Subject s, String stage) async =>
      GameRun.fromJson(await post('/fun/boss', {'subject': s.name, 'stage': stage}) as Json);
  Future<GameRun> startSpeed(Subject s) async =>
      GameRun.fromJson(await post('/fun/speed', {'subject': s.name}) as Json);
  Future<RunResult> finishRun(String run) async =>
      RunResult.fromJson(await post('/fun/runs/$run/finish') as Json);

  /// A mini-game played on the device: word_match | flip_cards | math_race | formula_cards.
  Future<({bool newBest, int best, Reward? reward})> played(String game, int score) async {
    final j = await post('/fun/played', {'game': game, 'score': score}) as Json;
    return (
      newBest: j['new_best'] as bool,
      best: j['best'] as int,
      reward: j['reward'] == null ? null : Reward.fromJson(j['reward'] as Json),
    );
  }

  Future<List<CardPair>> cards(String kind, {Subject subject = Subject.math, int n = 8}) async {
    final j = await get('/fun/cards?kind=$kind&subject=${subject.name}&n=$n') as Json;
    return [for (final p in j['pairs'] as List) CardPair.fromJson(p as Json)];
  }

  Future<({List<Interest> all, List<String> mine, int max})> interests() async {
    final j = await get('/fun/interests') as Json;
    return (
      all: [for (final i in j['all'] as List) Interest.fromJson(i as Json)],
      mine: [for (final i in j['mine'] as List) (i as Json)['id'] as String],
      max: j['max'] as int,
    );
  }

  Future<List<String>> setInterests(List<String> ids) async {
    final j = await _send('PUT', '/fun/interests', {'interests': ids}) as Json;
    return [for (final i in j['mine'] as List) (i as Json)['id'] as String];
  }

  /// Giải đấu tuần (league.dart models in fun.dart).
  Future<League> league() async => League.fromJson(await get('/league') as Json);
  Future<void> leagueSeen(String week) => post('/league/seen', {'week': week});
  Future<void> setChildLeague(String profileId, bool on, {bool newNick = false}) =>
      _send('PUT', '/parent/profiles/$profileId/league', {'on': on, 'new_nick': newNick});

  /// Parent area: challenges the children finished, until seen.
  Future<List<ChallengeNotice>> challenges() async => [
    for (final c in await get('/parent/challenges') as List) ChallengeNotice.fromJson(c as Json),
  ];
  Future<void> challengeSeen(String id) => post('/parent/challenges/$id/seen');

  // ------------------------------------------------------------ coming back every day (habits.dart)

  Future<ReviewState> review() async => ReviewState.fromJson(await get('/review') as Json);
  Future<RoundRun> startReview() async => RoundRun.fromJson(await post('/review/start') as Json);
  Future<MistakeBook> mistakes() async => MistakeBook.fromJson(await get('/mistakes') as Json);
  Future<RoundRun> startMistakes([String? mistake]) async =>
      RoundRun.fromJson(await post('/mistakes/start', {'mistake': mistake}) as Json);
  Future<Shop> shop() async => Shop.fromJson(await get('/shop') as Json);
  Future<Shop> buy(String item) async => Shop.fromJson(await post('/shop/buy', {'item': item}) as Json);
  Future<Shop> wear(String slot, String? item) async =>
      Shop.fromJson(await post('/shop/wear', {'slot': slot, 'item': item}) as Json);

  /// What to schedule as local notifications (empty unless a parent turned reminders on).
  Future<Reminders> reminders() async => Reminders.fromJson(await get('/reminders') as Json);
  Future<Reminders> childReminders(String profileId) async =>
      Reminders.fromJson(await get('/parent/profiles/$profileId/reminders') as Json);
  Future<Reminders> setChildReminders(String profileId, bool on, String time) async => Reminders.fromJson(
    await _send('PUT', '/parent/profiles/$profileId/reminders', {'on': on, 'time': time}) as Json,
  );

  Future<Goal?> childGoal(String profileId) async {
    final g = (await get('/parent/profiles/$profileId/goal') as Json)['goal'];
    return g == null ? null : Goal.fromJson(g as Json);
  }

  Future<Goal?> setChildGoal(String profileId, String title, int target) async {
    final g = (await _send('PUT', '/parent/profiles/$profileId/goal', {
      'title': title,
      'target': target,
    }) as Json)['goal'];
    return g == null ? null : Goal.fromJson(g as Json);
  }

  Future<void> childGoalGiven(String profileId) => post('/parent/profiles/$profileId/goal/given');
  Future<void> deleteChildGoal(String profileId) => _send('DELETE', '/parent/profiles/$profileId/goal');

  Future<ExamPlan> examPlan(String subject) async =>
      ExamPlan.fromJson(await get('/exam/plan?subject=$subject') as Json);
  Future<RoundRun> startMock(String subject) async =>
      RoundRun.fromJson(await post('/exam/mock', {'subject': subject}) as Json);

  Future<Book> book({Subject subject = Subject.math}) async =>
      Book.fromJson(await get('/learning/chapters?subject=${subject.name}') as Json);

  /// "Trên lớp đang học chương…"; null goes back to the school calendar.
  Future<Book> setChapter(String? chapter, {Subject subject = Subject.math}) async =>
      Book.fromJson(await post('/learning/position', {'subject': subject.name, 'chapter': chapter}) as Json);

  Future<Progress> progress({Subject subject = Subject.math}) async =>
      Progress.fromJson(await get('/learning/progress?subject=${subject.name}') as Json);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/client.dart';
import '../api/models.dart';
import 'push.dart';
import 'rewards.dart';

final apiProvider = Provider<ApiClient>((ref) => ApiClient());

class SessionState {
  const SessionState({this.loading = true, this.me});

  /// Still reading the saved token / asking the backend who we are.
  final bool loading;
  final Me? me;

  bool get loggedIn => me != null;
  Profile? get learner => me?.activeProfile;
}

/// Who is logged in on this tablet and which learner is using it. The session token lives in the
/// iOS Keychain / Android Keystore (flutter_secure_storage).
class SessionController extends Notifier<SessionState> {
  static const _key = 'hoccung.session';
  final _store = const FlutterSecureStorage();

  ApiClient get _api => ref.read(apiProvider);

  @override
  SessionState build() {
    Future.microtask(_restore);
    Future.microtask(Rewards.loadSound);
    // The star counter starts from the learner's profile; rewards update it after that.
    listenSelf((_, next) => Rewards.stars.value = next.learner?.stars ?? 0);
    return const SessionState();
  }

  Future<void> _restore() async {
    final token = await _store.read(key: _key);
    if (token == null) {
      state = const SessionState(loading: false);
      return;
    }
    _api.token = token;
    try {
      state = SessionState(loading: false, me: await _api.me());
    } on ApiError catch (e) {
      if (e.status == 401) await _store.delete(key: _key);
      state = const SessionState(loading: false);
    } catch (_) {
      // Offline: keep the token, show the login screen's connection error on the next action.
      state = const SessionState(loading: false);
    }
  }

  Future<void> _start((String, Me) login) async {
    final (token, me) = login;
    _api.token = token;
    await _store.write(key: _key, value: token);
    state = SessionState(loading: false, me: me);
  }

  Future<void> login(String email, String password) async => _start(await _api.login(email, password));
  Future<void> register(String email, String password) async => _start(await _api.register(email, password));

  /// A sign-in link opened the app (hoccung://xac-thuc?token=…).
  Future<void> verifyLink(String linkToken) async => _start(await _api.verifyLink(linkToken));

  Future<void> refresh() async => state = SessionState(loading: false, me: await _api.me());

  Future<void> chooseLearner(String profileId) async {
    await _api.activateProfile(profileId);
    await refresh();
  }

  Future<void> leaveLearner() async {
    // TODO(parent PIN): leaving learner mode will need the 6-digit parent PIN (screen A3).
    await _api.deactivateProfile();
    await refresh();
  }

  Future<void> logout() async {
    await PushService.unregister(_api);
    try {
      await _api.logout();
    } catch (_) {
      // the token is dropped here either way
    }
    _api.token = null;
    await _store.delete(key: _key);
    state = const SessionState(loading: false);
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);

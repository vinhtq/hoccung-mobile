import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/album_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/games_screen.dart';
import 'screens/habits_screens.dart';
import 'screens/homework_screen.dart';
import 'screens/learner_shell.dart';
import 'screens/login_screen.dart';
import 'screens/practice_screen.dart';
import 'screens/profiles_screen.dart';
import 'screens/progress_screen.dart';
import 'state/reminders.dart';
import 'state/session.dart';
import 'theme.dart';

/// Screens follow the web app's paths. Where you may be depends on the session: not logged in →
/// /dang-nhap; logged in, no learner chosen on this tablet → /phu-huynh; else the learner area.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, st) {
      final s = ref.read(sessionProvider);
      final at = st.matchedLocation;
      // Opened straight at a deep link (e.g. /bai-tap/<id>): wait on the splash, but keep where we
      // were going so we can land there once the session is ready.
      if (s.loading) {
        return at == '/' ? null : Uri(path: '/', queryParameters: {'from': st.uri.toString()}).toString();
      }
      if (!s.loggedIn) return at == '/dang-nhap' ? null : '/dang-nhap';
      if (s.learner == null) return at == '/phu-huynh' ? null : '/phu-huynh';
      if (at == '/') return _safeFrom(st.uri.queryParameters['from']) ?? '/hoc';
      if (at == '/dang-nhap' || at == '/phu-huynh') return '/hoc';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _Splash()),
      GoRoute(path: '/dang-nhap', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/phu-huynh', builder: (_, _) => const ProfilesScreen()),
      ShellRoute(
        builder: (_, st, child) => _ReminderSync(
          child: LearnerShell(location: st.matchedLocation, child: child),
        ),
        routes: [
          GoRoute(
            path: '/hoc',
            pageBuilder: (_, st) =>
                NoTransitionPage(child: ChatScreen(openConversationId: st.uri.queryParameters['c'])),
          ),
          GoRoute(
            path: '/luyen-tap',
            pageBuilder: (_, st) => NoTransitionPage(
              key: ValueKey('practice-${st.uri.queryParameters['skill']}'),
              child: PracticeScreen(skill: st.uri.queryParameters['skill']),
            ),
          ),
          GoRoute(
            path: '/bai-tap',
            pageBuilder: (_, _) => const NoTransitionPage(child: HomeworkListScreen()),
          ),
          GoRoute(
            path: '/bai-tap/:id',
            pageBuilder: (_, st) => NoTransitionPage(
              key: ValueKey('homework-${st.pathParameters['id']}'),
              child: HomeworkDetailScreen(id: st.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: '/tien-do',
            pageBuilder: (_, _) => const NoTransitionPage(child: ProgressScreen()),
          ),
          GoRoute(
            path: '/vui-choi',
            pageBuilder: (_, _) => const NoTransitionPage(child: GamesScreen()),
          ),
          GoRoute(
            path: '/album',
            pageBuilder: (_, _) => const NoTransitionPage(child: AlbumScreen()),
          ),
          GoRoute(
            path: '/so-tay',
            pageBuilder: (_, _) => const NoTransitionPage(child: MistakesScreen()),
          ),
          GoRoute(
            path: '/cua-hang',
            pageBuilder: (_, _) => const NoTransitionPage(child: ShopScreen()),
          ),
          GoRoute(
            path: '/on-thi',
            pageBuilder: (_, _) => const NoTransitionPage(child: ExamScreen()),
          ),
        ],
      ),
    ],
  );
});

/// Only an in-app learner path is followed (no other host, no splash/login loops).
String? _safeFrom(String? from) {
  if (from == null || !from.startsWith('/') || from.startsWith('//')) return null;
  final path = Uri.tryParse(from)?.path ?? '';
  const learnerAreas = [
    '/hoc',
    '/luyen-tap',
    '/bai-tap',
    '/tien-do',
    '/vui-choi',
    '/so-tay',
    '/cua-hang',
    '/on-thi',
  ];
  return learnerAreas.any((a) => path == a || path.startsWith('$a/')) ? from : null;
}

/// Schedules the learner's reminders on the device when their area opens and when the app comes back.
class _ReminderSync extends ConsumerStatefulWidget {
  const _ReminderSync({required this.child});
  final Widget child;

  @override
  ConsumerState<_ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<_ReminderSync> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    ReminderService.sync(ref.read(apiProvider));
    _life = AppLifecycleListener(onResume: () => ReminderService.sync(ref.read(apiProvider)));
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: CircularProgressIndicator(color: C.violet)),
  );
}

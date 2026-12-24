import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'api/client.dart';
import 'router.dart';
import 'state/push.dart';
import 'state/session.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: HocCungApp()));
}

final _messenger = GlobalKey<ScaffoldMessengerState>();

class HocCungApp extends ConsumerStatefulWidget {
  const HocCungApp({super.key});

  @override
  ConsumerState<HocCungApp> createState() => _HocCungAppState();
}

class _HocCungAppState extends ConsumerState<HocCungApp> {
  StreamSubscription<Uri>? _links;

  @override
  void initState() {
    super.initState();
    // Tablet-first: the app is designed for iPad, landscape and portrait.
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    _links = AppLinks().uriLinkStream.listen(_onLink, onError: (_) {});
    // Push notifications once a family is signed in (at each start too: the token can change).
    ref.listenManual(sessionProvider, (before, now) {
      if (now.loggedIn && !(before?.loggedIn ?? false)) {
        PushService.register(ref.read(apiProvider), open: (route) => ref.read(routerProvider).go(route));
      }
    }, fireImmediately: true);
  }

  /// A sign-in link from the email: hoccung://xac-thuc?token=… (from the web page the email
  /// opens), or later https://hoccung.com/xac-thuc?token=… as an Apple universal link.
  Future<void> _onLink(Uri uri) async {
    final isLogin = uri.host == 'xac-thuc' || uri.path.endsWith('/xac-thuc');
    final token = uri.queryParameters['token'];
    if (!isLogin || token == null) return;
    try {
      await ref.read(sessionProvider.notifier).verifyLink(token);
    } catch (e) {
      _messenger.currentState?.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Học cùng',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      scaffoldMessengerKey: _messenger,
      routerConfig: ref.watch(routerProvider),
    );
  }
}

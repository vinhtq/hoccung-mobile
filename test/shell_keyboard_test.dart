import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/screens/learner_shell.dart';
import 'package:hoccung/state/session.dart';
import 'package:material_ui/material_ui.dart';

class _NoSession extends SessionController {
  @override
  SessionState build() => const SessionState(loading: false);
}

void main() {
  testWidgets('the rail fits above the keyboard on an iPad in landscape', (tester) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 420); // keyboard up
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(_NoSession.new)],
        child: const MaterialApp(
          home: LearnerShell(location: '/hoc', child: SizedBox.expand()),
        ),
      ),
    );
    expect(tester.takeException(), isNull); // no "RenderFlex overflowed"
    expect(find.text('Hỏi bài'), findsOneWidget);
    expect(find.text('Đổi người học'), findsNothing);
  });
}

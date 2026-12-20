import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/client.dart';
import 'package:hoccung/screens/chat_screen.dart';
import 'package:hoccung/screens/learner_shell.dart';
import 'package:hoccung/state/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _NoSession extends SessionController {
  @override
  SessionState build() => const SessionState(loading: false);
}

/// The API of a session that already has a long conversation.
ApiClient _api() => ApiClient(
  httpClient: MockClient((req) async {
    final path = req.url.path;
    Object body;
    if (path.endsWith('/budget')) {
      body = {'full_used': 1, 'full_limit': 20, 'saver_used': 0, 'saver_limit': 0, 'tier': 'full'};
    } else if (path.endsWith('/learning/today')) {
      body = {'returning': false, 'suggestions': <Object>[]};
    } else if (path.endsWith('/conversations')) {
      body = <Object>[];
    } else if (path.contains('/conversations/c1')) {
      body = {
        'id': 'c1',
        'subject': 'math',
        'item_id': null,
        'title': 'Ôn tập',
        'messages': [
          for (var i = 0; i < 24; i++)
            {
              'id': 'm$i',
              'role': i.isEven ? 'assistant' : 'user',
              'content': i.isEven ? 'Câu hỏi số $i: tính $i + 5 bằng bao nhiêu?' : '${i + 5}',
              'tools': <Object>[],
            },
        ],
      };
    } else {
      return http.Response('{}', 404);
    }
    return http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

void main() {
  testWidgets('the newest message stays in view when the keyboard comes up', (tester) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(_NoSession.new), apiProvider.overrideWithValue(_api())],
        child: const MaterialApp(
          home: LearnerShell(
            location: '/hoc',
            child: ChatScreen(openConversationId: 'c1'),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The conversation: the list with a scroll controller (the side panel's has none).
    final list = find.descendant(
      of: find.byWidgetPredicate((w) => w is ListView && w.controller != null),
      matching: find.byType(Scrollable),
    );
    ScrollPosition position() => tester.state<ScrollableState>(list).position;
    position().jumpTo(position().maxScrollExtent);
    await tester.pump();

    // The keyboard slides up over a few frames, as on an iPad.
    await tester.tap(find.byType(TextField));
    for (final h in [100.0, 250.0, 400.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: h);
      await tester.pump();
      await tester.pump();
    }
    expect(position().pixels, closeTo(position().maxScrollExtent, 1));
    expect(find.text('Câu hỏi số 22: tính 22 + 5 bằng bao nhiêu?'), findsOneWidget);
  });
}

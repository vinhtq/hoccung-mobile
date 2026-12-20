import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/client.dart';
import 'package:hoccung/state/session.dart';
import 'package:hoccung/widgets/chapter_bar.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> _book(String chapter, bool picked) => {
  'subject': 'math',
  'series': 'kntt',
  'series_name': 'Kết nối tri thức với cuộc sống',
  'grade': 2,
  'week': 16,
  'picked': picked,
  'current': {'chapter': chapter, 'lesson': chapter == 'kntt.2.6' ? 29 : 37},
  'chapters': [
    {
      'code': 'kntt.2.6',
      'n': 6,
      'name': 'Ngày – giờ, giờ – phút, ngày – tháng',
      'status': chapter == 'kntt.2.6' ? 'current' : 'done',
      'lessons': [
        {
          'n': 29,
          'name': 'Ngày – giờ, giờ – phút',
          'skills': [
            {'code': 'm2.clock', 'name': 'Xem đồng hồ', 'level': 'new'},
          ],
        },
      ],
    },
    {
      'code': 'kntt.2.8',
      'n': 8,
      'name': 'Phép nhân, phép chia',
      'status': chapter == 'kntt.2.8' ? 'current' : 'upcoming',
      'lessons': [
        {'n': 37, 'name': 'Phép nhân', 'skills': <Object>[]},
      ],
    },
  ],
};

void main() {
  testWidgets('shows the class lesson and moves to the chapter the learner picks', (tester) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final posted = <Object?>[];
    final api = ApiClient(
      httpClient: MockClient((req) async {
        Object body;
        if (req.url.path.endsWith('/learning/chapters')) {
          body = _book('kntt.2.6', false);
        } else if (req.url.path.endsWith('/learning/position')) {
          final sent = jsonDecode(req.body) as Map<String, Object?>;
          posted.add(sent['chapter']);
          body = _book(sent['chapter'] as String, true);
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
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: Scaffold(body: ChapterBar())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chương 6. Ngày – giờ, giờ – phút, ngày – tháng'), findsOneWidget);
    expect(find.text('Bài 29. Ngày – giờ, giờ – phút'), findsOneWidget);
    expect(find.text('Luyện bài này'), findsOneWidget);

    await tester.tap(find.text('Đổi chương'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chương 8. Phép nhân, phép chia'));
    await tester.pumpAndSettle();
    expect(posted, ['kntt.2.8']);
    expect(find.text('Bài 37. Phép nhân'), findsOneWidget);
    expect(find.text('Luyện bài này'), findsNothing); // a lesson without practice
  });
}

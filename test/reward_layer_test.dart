import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/models.dart';
import 'package:hoccung/state/rewards.dart';
import 'package:hoccung/widgets/reward_layer.dart';
import 'package:material_ui/material_ui.dart';

Reward _reward({int stars = 3, Map<String, Object?>? sticker, bool fun = true}) => Reward.fromJson({
  'added': 1,
  'stars': stars,
  'next_sticker_in': 10 - stars % 10,
  'sticker': sticker,
  'fun': fun,
});

void main() {
  setUp(() {
    Rewards.soundOn.value = false; // no audio plugin in tests
    Rewards.stars.value = 0;
  });

  Widget app() => const MaterialApp(
    home: Scaffold(
      body: RewardLayer(child: Center(child: StarBadge())),
    ),
  );

  testWidgets('a right answer shows +1 star and updates the counter', (tester) async {
    await tester.pumpWidget(app());
    Rewards.show(_reward());
    await tester.pump();
    expect(find.textContaining('+1 ⭐'), findsOneWidget);
    expect(find.textContaining('Thêm 7 sao nữa'), findsOneWidget);
    expect(find.text('⭐ 3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('+1 ⭐'), findsNothing);
  });

  testWidgets('a new sticker opens its card', (tester) async {
    await tester.pumpWidget(app());
    Rewards.show(_reward(stars: 10, sticker: {'id': 'cun', 'emoji': '🐶', 'name': 'Cún con'}));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Cún con'), findsOneWidget);
    await tester.tap(find.text('Học tiếp'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Cún con'), findsNothing);
  });

  testWidgets('effects off (lớp 6 and up): only the count changes', (tester) async {
    await tester.pumpWidget(app());
    Rewards.show(_reward(stars: 4, fun: false));
    await tester.pump();
    expect(find.textContaining('+1 ⭐'), findsNothing);
    expect(Rewards.stars.value, 4);
  });
}

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/story_composer.dart';
import 'package:uniscope_mobile/features/home/feed/story_moment.dart';

class _FakeApi extends CommunityApi {
  _FakeApi() : super(Dio());

  @override
  Future<List<String>> blockedWords() async => const [];
}

Widget _host() {
  return ProviderScope(
    overrides: [communityApiProvider.overrideWithValue(_FakeApi())],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showStoryComposer(context, mentor: false),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('UNI-90: the story is typed on the card itself, with no separate '
      '"own words" box', (tester) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // One text field, and it is on the card.
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    expect(
      find.descendant(of: find.byType(StoryMomentCard), matching: field),
      findsOneWidget,
    );
    // The old box and its hint are gone; the card carries its own hint.
    expect(find.text('Write anything, in your own words'), findsNothing);
    expect(find.text('What is on your mind?'), findsOneWidget);
    // Nothing typed yet, nothing to count.
    expect(find.textContaining('/'), findsNothing);
  });

  testWidgets(
    'tapping the card puts the cursor on it, and typing shows there',
    (tester) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final focus = tester.widget<TextField>(find.byType(TextField)).focusNode!;
      expect(focus.hasFocus, isFalse);

      // A tap near the card's corner, well away from the one line of text.
      final card = tester.getRect(find.byType(StoryMomentCard));
      await tester.tapAt(card.topLeft + const Offset(14, 14));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);

      await tester.enterText(find.byType(TextField), 'Counselling day 1');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(StoryMomentCard),
          matching: find.text('Counselling day 1'),
        ),
        findsOneWidget,
      );
      // The share button is ready, and the count sits by "Font and size".
      expect(find.text('Add to your story'), findsOneWidget);
      expect(find.text('17/${kStoryLineMax}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

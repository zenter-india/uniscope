import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/scope_composer.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart';
import 'package:uniscope_mobile/features/home/feed/story_composer.dart';

class _FakeApi extends CommunityApi {
  _FakeApi() : super(Dio());

  @override
  Future<List<String>> blockedWords() async => const [];
}

/// A small phone (360x640) with the keyboard open (300 tall), the tightest
/// case the composers have to fit.
const _phone = Size(360, 640);
const _keyboard = 300.0;

void _smallPhoneWithKeyboard(WidgetTester tester) {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  addTearDown(tester.view.reset);
}

Widget _host(double textScale, void Function(BuildContext) open) {
  return ProviderScope(
    overrides: [communityApiProvider.overrideWithValue(_FakeApi())],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The vertical scroll view that holds [label] (the controls, as opposed to
/// the horizontal chip rows inside it).
Finder _scrollHolding(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical,
  ),
);

/// The visible part of the pinned card: the scroll view around the card.
Rect _cardViewport(WidgetTester tester) => tester.getRect(
  find
      .ancestor(
        of: find.byType(ScopeCanvas),
        matching: find.byType(SingleChildScrollView),
      )
      .first,
);

/// Everything above the keyboard.
double get _visibleBottom => _phone.height - _keyboard;

void main() {
  for (final scale in [1.0, 1.4]) {
    for (final type in [
      PostType.insight,
      PostType.ask,
      PostType.tip,
      PostType.poll,
    ]) {
      testWidgets(
        'Create post, ${type.label}, text x$scale: the card stays pinned above '
        'the keyboard while the controls scroll, with no overflow',
        (tester) async {
          _smallPhoneWithKeyboard(tester);
          await tester.pumpWidget(
            _host(
              scale,
              (c) => showScopeComposer(c, author: 'Anu', initialType: type),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();

          // The card is on screen, above the keyboard, with room left under
          // it for the controls.
          final before = _cardViewport(tester);
          expect(before.top, greaterThanOrEqualTo(0));
          expect(before.bottom, lessThan(_visibleBottom));
          expect(find.byType(ScopeCanvas), findsOneWidget);

          // Typing a lot keeps the card in place (it scrolls inside itself).
          await tester.enterText(find.byType(TextField).first, 'Hello ' * 40);
          await tester.pumpAndSettle();
          final typed = _cardViewport(tester);
          expect(typed.top, before.top);
          expect(typed.bottom, lessThan(_visibleBottom));
          // The words it shows are the ones typed.
          expect(
            find.descendant(
              of: find.byType(ScopeCanvas),
              matching: find.textContaining('Hello'),
              skipOffstage: false,
            ),
            findsWidgets,
          );

          // Scroll the controls all the way down: the card has not moved, and
          // the last control (Text colour) has come into view above the keyboard.
          final controls = _scrollHolding('Highlight');
          final textColourBefore = tester.getTopLeft(find.text('Text colour'));
          await tester.drag(controls, const Offset(0, -2000));
          await tester.pumpAndSettle();
          final after = _cardViewport(tester);
          expect(after, typed);
          final textColourAfter = tester.getTopLeft(find.text('Text colour'));
          expect(textColourAfter.dy, lessThan(textColourBefore.dy));
          expect(textColourAfter.dy, lessThan(_visibleBottom));

          // Changing a control updates the card at once, still pinned.
          final centre = find.byIcon(Icons.format_align_center_rounded);
          await tester.ensureVisible(centre);
          await tester.pumpAndSettle();
          await tester.tap(centre);
          await tester.pumpAndSettle();
          expect(_cardViewport(tester), typed);
          expect(
            tester.widget<TextField>(find.byType(TextField).first).textAlign,
            TextAlign.center,
          );

          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Poll: an option field scrolls into view above the keyboard, the '
      'card stays put', (tester) async {
    _smallPhoneWithKeyboard(tester);
    await tester.pumpWidget(
      _host(
        1.0,
        (c) => showScopeComposer(c, author: 'Anu', initialType: PostType.poll),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final before = _cardViewport(tester);

    final option = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Option 2',
    );
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    await tester.enterText(option, 'Option text');
    await tester.pumpAndSettle();

    expect(tester.getRect(option).bottom, lessThanOrEqualTo(_visibleBottom));
    expect(_cardViewport(tester), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Create post with the keyboard closed on a tall phone is not cramped: the '
    'card keeps its full height',
    (tester) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(1.0, (c) => showScopeComposer(c, author: 'Anu')),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // The card is shown in full, not squeezed into a scroll box.
      final card = tester.getSize(find.byType(ScopeCanvas)).height;
      expect(card, greaterThanOrEqualTo(210));
      expect(_cardViewport(tester).height, card);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 1.4]) {
    testWidgets(
      'New story, text x$scale: the card stays pinned above the keyboard '
      'while the controls scroll, with no overflow',
      (tester) async {
        _smallPhoneWithKeyboard(tester);
        await tester.pumpWidget(
          _host(scale, (c) => showStoryComposer(c, mentor: false)),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final card = find.byType(StoryMomentCard);
        expect(card, findsOneWidget);
        final before = tester.getRect(card);
        expect(before.top, greaterThanOrEqualTo(0));
        expect(before.bottom, lessThan(_visibleBottom));
        // It keeps its 9:12.5 shape.
        expect(before.width / before.height, closeTo(9 / 12.5, 0.01));

        // Typing shows on the card.
        await tester.enterText(find.byType(TextField), 'Counselling day 1');
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: card,
            matching: find.textContaining(
              'Counselling day 1',
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );

        // Scroll the controls down: the card has not moved.
        final controls = find.byWidgetPredicate(
          (w) => w is ListView && w.scrollDirection == Axis.vertical,
        );
        final scrollable = find
            .descendant(of: controls, matching: find.byType(Scrollable))
            .first;
        final position = tester.state<ScrollableState>(scrollable).position;
        final startedAt = position.pixels;
        await tester.scrollUntilVisible(
          find.text('Text colour'),
          40,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(startedAt));
        expect(tester.getRect(card), before);
        expect(
          tester.getBottomLeft(find.text('Text colour')).dy,
          lessThan(_visibleBottom),
        );

        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'New story on a tall phone with the keyboard closed keeps the card at '
    'its full 240 x 333 size',
    (tester) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(1.0, (c) => showStoryComposer(c, mentor: false)),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final size = tester.getSize(find.byType(StoryMomentCard));
      expect(size.width, closeTo(240, 0.5));
      expect(size.height, closeTo(333, 0.5));
      expect(tester.takeException(), isNull);
    },
  );
}

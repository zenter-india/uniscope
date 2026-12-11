import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart';

// A tip has a round icon at the left, with the words beside it. Centred words
// used to centre in the space beside the icon, so they sat right of the card's
// middle. They now centre on the card.
Widget _tip({required bool centered, PostType type = PostType.tip}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          child: ScopeCanvas(
            theme: kScopeThemes.first,
            type: type,
            author: 'Anu',
            fixedHeight: 216,
            centerText: centered,
            body: const SizedBox.shrink(),
            fitBody: (w, h) => SizedBox(
              width: w,
              child: const Text(
                'Go for it',
                key: Key('words'),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('centred words on a tip are centred on the card', (tester) async {
    await tester.pumpWidget(_tip(centered: true));
    final card = tester.getRect(find.byType(ScopeCanvas));
    final words = tester.getRect(find.byKey(const Key('words')));
    expect(words.center.dx, closeTo(card.center.dx, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('words that are not centred keep the icon-side layout', (
    tester,
  ) async {
    await tester.pumpWidget(_tip(centered: false));
    final card = tester.getRect(find.byType(ScopeCanvas));
    final words = tester.getRect(find.byKey(const Key('words')));
    // The column starts after the icon, so it sits right of the card's middle.
    expect(words.center.dx, greaterThan(card.center.dx + 10));
  });

  testWidgets('other post types centre on the card as they always did', (
    tester,
  ) async {
    await tester.pumpWidget(_tip(centered: true, type: PostType.insight));
    final card = tester.getRect(find.byType(ScopeCanvas));
    final words = tester.getRect(find.byKey(const Key('words')));
    expect(words.center.dx, closeTo(card.center.dx, 0.5));
  });
}

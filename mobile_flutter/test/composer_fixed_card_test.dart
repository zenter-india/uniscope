import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/scope_composer.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart';

// The preview card in "Create post" is the same near-square card the feed
// shows (height 1.05 x width), whatever is typed, so what you write is what
// people see.
class _FakeApi extends CommunityApi {
  _FakeApi() : super(Dio());

  @override
  Future<List<String>> blockedWords() async => const [];
}

Future<void> _open(WidgetTester tester, PostType type) async {
  tester.view.physicalSize = const Size(411, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [communityApiProvider.overrideWithValue(_FakeApi())],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showScopeComposer(
                  context,
                  author: 'Anu',
                  initialType: type,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  for (final type in [
    PostType.insight,
    PostType.ask,
    PostType.tip,
    PostType.poll,
  ]) {
    testWidgets('${type.label}: the preview is the feed\'s near-square card, '
        'empty or full', (tester) async {
      await _open(tester, type);
      final canvas = find.byType(ScopeCanvas);
      final empty = tester.getSize(canvas);
      if (type == PostType.poll) {
        // taller only as far as its options need
        expect(
          empty.height,
          greaterThanOrEqualTo(empty.width * ScopePostCard.cardAspect - 0.5),
        );
      } else {
        expect(
          empty.height,
          closeTo(empty.width * ScopePostCard.cardAspect, 0.5),
        );
      }

      await tester.enterText(
        find.byType(TextField).first,
        'A long thought. ' * 18,
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(canvas), empty);

      // The words that do not fit scroll inside the card; nothing overflows.
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('typing past the end of the card keeps the cursor line in view', (
    tester,
  ) async {
    await _open(tester, PostType.insight);
    await tester.enterText(
      find.byType(TextField).first,
      'Line of words. ' * 18,
    );
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byType(ScopeCanvas));
    final field = tester.getRect(find.byType(TextField).first);
    expect(field.left, greaterThanOrEqualTo(card.left));
    expect(field.right, lessThanOrEqualTo(card.right));
    expect(tester.takeException(), isNull);
  });
}

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/scope_composer.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

// With the text-size slider at its largest, the preview used to shrink the
// words, find lots of spare room, grow them back, overflow, and shrink again,
// on every frame, so the card flickered between two layouts. After a few
// frames the size has to stop changing.
class _FakeApi extends CommunityApi {
  _FakeApi() : super(Dio());

  @override
  Future<List<String>> blockedWords() async => const [];
}

Future<void> _open(WidgetTester tester) async {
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
                  initialType: PostType.tip,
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
  const texts = [
    "oh shit that's super good",
    'Revise the hard chapters first, then the easy ones',
    'Sleep matters more than one extra hour of studying',
    'Ask seniors early. They know what the syllabus hides.',
    'Small steps every day',
  ];

  for (final text in texts) {
    testWidgets('largest text size settles: "$text"', (tester) async {
      await _open(tester);
      await tester.drag(find.byType(Slider).first, const Offset(600, 0));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, text);

      // Let the first corrections happen, then watch the words' box.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final heights = <double>[];
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        heights.add(tester.getSize(find.byType(TextField).first).height);
      }
      expect(
        heights.toSet().length,
        1,
        reason: 'the preview kept resizing its words: $heights',
      );
      expect(tester.takeException(), isNull);
    });
  }
}

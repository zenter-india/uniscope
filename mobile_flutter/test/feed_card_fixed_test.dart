import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/rich_text.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart';

// Every card in the feed is the same near-square size, the coloured card runs
// edge to edge, and however much (or however big) the words are, they shrink
// to stay inside it.
ScopePost _post(PostType type, String text, {int size = kDefaultSizeLevel}) =>
    ScopePost(
      id: 'p1',
      type: type,
      text: text,
      createdAt: DateTime(2026, 12, 8),
      author: const CommunityAuthor(
        id: 'a1',
        displayName: 'Anu',
        role: 'MENTOR',
        detail: '',
      ),
      size: size,
    );

Future<void> _show(WidgetTester t, ScopePost post, {double width = 360}) async {
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Center(
            child: SizedBox(
              width: width,
              child: ScopePostCard(
                post: post,
                onReact: (_) {},
                onSave: () {},
                onShare: () {},
                onComments: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('short and long posts are the same size, edge to edge', (
    t,
  ) async {
    await _show(t, _post(PostType.insight, 'Short.'));
    final canvas = find.byType(ScopeCanvas);
    final short = t.getSize(canvas);
    final card = t.getSize(find.byType(ScopePostCard));

    await _show(
      t,
      _post(PostType.insight, 'A long thought that goes on. ' * 20),
    );
    final long = t.getSize(canvas);

    expect(long, short);
    // runs across the whole outer card (less its 1px border each side)
    expect(short.width, card.width - 2);
    expect(short.height, closeTo(short.width * ScopePostCard.cardAspect, 0.5));
  });

  testWidgets('every kind of post is the same size', (t) async {
    final sizes = <Size>[];
    for (final type in [
      PostType.ask,
      PostType.insight,
      PostType.tip,
      PostType.story,
    ]) {
      await _show(t, _post(type, 'Same card for all.'));
      sizes.add(t.getSize(find.byType(ScopeCanvas)));
    }
    expect(sizes.toSet().length, 1);
  });

  testWidgets('a long post at the biggest size stays inside the card', (
    t,
  ) async {
    await _show(
      t,
      _post(
        PostType.insight,
        'Big words that go on and on and on. ' * 12,
        size: kSizeLevels - 1,
      ),
    );
    expect(t.takeException(), isNull);
    final canvas = t.getRect(find.byType(ScopeCanvas));
    final inside = find.descendant(
      of: find.byType(ScopeCanvas),
      matching: find.byType(RichText),
    );
    for (var i = 0; i < inside.evaluate().length; i++) {
      // the painted rectangle, scaling included
      final r = t.getRect(inside.at(i));
      expect(r.top, greaterThanOrEqualTo(canvas.top - 0.5), reason: '#$i $r');
      expect(
        r.bottom,
        lessThanOrEqualTo(canvas.bottom + 0.5),
        reason: '#$i $r',
      );
    }
  });
}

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

ScopePost _poll(String question, List<String> options) => ScopePost(
  id: 'p2',
  type: PostType.poll,
  text: question,
  createdAt: DateTime(2026, 12, 8),
  author: const CommunityAuthor(
    id: 'a1',
    displayName: 'Anu',
    role: 'MENTOR',
    detail: '',
  ),
  poll: ScopePoll(
    options: [
      for (final (i, o) in options.indexed)
        PollOption(id: 'o$i', text: o, votes: 0),
    ],
    totalVotes: 0,
    endsAt: DateTime(2026, 12, 20),
    closed: false,
  ),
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

  for (final width in [360.0, 411.0]) {
    testWidgets('a poll with four long options keeps the card size and a '
        'readable question (card width $width)', (t) async {
      await _show(
        t,
        _poll('Which route would you take after Class 12 if you could pick?', [
          'MBBS at a government college, even far from home',
          'BDS at a good private college close to home',
          'Engineering first, then a medical entrance again',
          'Take a drop year and try for a top rank again',
        ]),
        width: width,
      );
      expect(t.takeException(), isNull);
      final canvas = find.byType(ScopeCanvas);
      final size = t.getSize(canvas);
      // A poll is the usual card, only taller when its options need room.
      expect(
        size.height,
        greaterThanOrEqualTo(size.width * ScopePostCard.cardAspect - 0.5),
      );

      // Whatever the words and options need is scaled down to fit, never cut.
      final box = t.getRect(canvas);
      final inside = find.descendant(
        of: canvas,
        matching: find.byType(RichText),
      );
      for (var i = 0; i < inside.evaluate().length; i++) {
        final r = t.getRect(inside.at(i));
        expect(r.top, greaterThanOrEqualTo(box.top - 0.5), reason: '#$i $r');
        expect(r.bottom, lessThanOrEqualTo(box.bottom + 0.5), reason: '#$i $r');
      }

      // How much the question and options were shrunk (1 = not at all).
      final fitted = find.descendant(
        of: canvas,
        matching: find.byType(FittedBox),
      );
      var scale = 1.0;
      if (fitted.evaluate().isNotEmpty) {
        final f = t.getSize(fitted.first);
        final child = t.getSize(
          find
              .descendant(of: fitted.first, matching: find.byType(Column))
              .first,
        );
        scale = [
          1.0,
          f.width / child.width,
          f.height / child.height,
        ].reduce((a, b) => a < b ? a : b);
      }
      expect(scale, greaterThanOrEqualTo(0.75));
    });
  }
}

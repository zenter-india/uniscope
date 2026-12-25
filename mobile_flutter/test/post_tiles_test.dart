import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/community_feed_controller.dart';
import 'package:uniscope_mobile/features/home/feed/community_post_list.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_tile.dart';

// My posts and Saved posts show two square tiles to a row. A tile is square,
// has the type at the top left and a menu at the top right, fades long words
// out at the bottom, shows counts along the foot, and a poll shows its leading
// choices. Tapping a tile opens the whole post.
ScopePost _post(
  String id,
  PostType type,
  String text, {
  bool mine = true,
  bool saved = false,
  int comments = 3,
  ScopePoll? poll,
}) => ScopePost(
  id: id,
  type: type,
  text: text,
  createdAt: DateTime(2026, 12, 8),
  author: const CommunityAuthor(
    id: 'a1',
    displayName: 'Anu',
    role: 'MENTOR',
    detail: '',
  ),
  counts: {Reaction.helpful: 4, Reaction.loved: 2},
  commentCount: comments,
  mine: mine,
  saved: saved,
  poll: poll,
);

ScopePoll _poll() => ScopePoll(
  options: const [
    PollOption(id: 'a', text: 'Government college', votes: 3),
    PollOption(id: 'b', text: 'Private college', votes: 9),
    PollOption(id: 'c', text: 'Drop a year', votes: 6),
    PollOption(id: 'd', text: 'Abroad', votes: 0),
  ],
  totalVotes: 18,
  endsAt: DateTime(2030),
  closed: false,
);

class _FakeApi extends CommunityApi {
  _FakeApi(this.posts) : super(Dio());
  final List<ScopePost> posts;

  @override
  Future<List<String>> blockedWords() async => const [];

  @override
  Future<({List<ScopePost> posts, String? next})> list({
    PostType? type,
    bool saved = false,
    bool mine = false,
    String? authorId,
    int? limit,
    String? cursor,
  }) async => (posts: posts, next: null);
}

Future<void> _tile(
  WidgetTester t,
  ScopePost post, {
  double width = 170,
  VoidCallback? onOpen,
  VoidCallback? onDelete,
  VoidCallback? onReport,
  VoidCallback? onUnsave,
}) async {
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: width,
            child: ScopePostTile(
              post: post,
              onOpen: onOpen ?? () {},
              onDelete: onDelete,
              onReport: onReport,
              onUnsave: onUnsave,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('tile', () {
    testWidgets('shows the type, the words and the counts', (t) async {
      await _tile(t, _post('1', PostType.tip, 'Sleep before the exam.'));
      expect(find.text('TIP'), findsOneWidget);
      expect(
        find.textContaining('Sleep before the exam.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('6'), findsOneWidget); // 4 + 2 reactions
      expect(find.text('3'), findsOneWidget); // comments
      expect(t.takeException(), isNull);
    });

    testWidgets('a very long post fades at the bottom and does not overflow', (
      t,
    ) async {
      await _tile(
        t,
        _post('1', PostType.insight, 'A long thought that goes on. ' * 60),
      );
      expect(t.takeException(), isNull);
      // The fade is a mask over the words, kept inside the tile.
      expect(find.byType(ShaderMask), findsWidgets);
      final tile = t.getRect(find.byType(ScopePostTile));
      final mask = t.getRect(find.byType(ShaderMask).first);
      expect(mask.top, greaterThanOrEqualTo(tile.top));
      expect(mask.bottom, lessThanOrEqualTo(tile.bottom));
    });

    testWidgets('a poll shows its two leading choices, most votes first', (
      t,
    ) async {
      await _tile(t, _post('1', PostType.poll, 'Which way?', poll: _poll()));
      expect(find.text('Private college'), findsOneWidget);
      expect(find.text('Drop a year'), findsOneWidget);
      expect(find.text('Government college'), findsNothing);
      expect(find.text('50%'), findsOneWidget); // 9 of 18
      expect(t.takeException(), isNull);
      expect(
        t.getTopLeft(find.text('Private college')).dy,
        lessThan(t.getTopLeft(find.text('Drop a year')).dy),
      );
    });

    test('ties between choices keep the order they were written in', () {
      final poll = ScopePoll(
        options: const [
          PollOption(id: 'a', text: 'A', votes: 2),
          PollOption(id: 'b', text: 'B', votes: 2),
          PollOption(id: 'c', text: 'C', votes: 2),
        ],
        totalVotes: 6,
        endsAt: DateTime(2030),
        closed: false,
      );
      expect(
        [for (final o in ScopePostTile.topChoices(poll)) o.id],
        ['a', 'b'],
      );
    });

    testWidgets('tapping opens the post', (t) async {
      var opened = 0;
      await _tile(
        t,
        _post('1', PostType.ask, 'Which college?'),
        onOpen: () => opened++,
      );
      await t.tap(find.byType(ScopePostTile));
      expect(opened, 1);
    });

    testWidgets('the menu: my post can be deleted, a saved one un-saved or '
        'reported', (t) async {
      await _tile(
        t,
        _post('1', PostType.ask, 'Mine', mine: true),
        onDelete: () {},
      );
      await t.tap(find.byIcon(Icons.more_horiz_rounded));
      await t.pumpAndSettle();
      expect(find.text('Delete post'), findsOneWidget);
      expect(find.text('Report post'), findsNothing);
      await t.tapAt(const Offset(5, 5)); // close it
      await t.pumpAndSettle();

      var unsaved = 0;
      await _tile(
        t,
        _post('2', PostType.ask, 'Theirs', mine: false, saved: true),
        onUnsave: () => unsaved++,
        onReport: () {},
      );
      await t.tap(find.byIcon(Icons.more_horiz_rounded));
      await t.pumpAndSettle();
      expect(find.text('Remove from saved'), findsOneWidget);
      expect(find.text('Report post'), findsOneWidget);
      expect(find.text('Delete post'), findsNothing);
      await t.tap(find.text('Remove from saved'));
      await t.pumpAndSettle();
      expect(unsaved, 1);
    });
  });

  group('My posts / Saved list', () {
    Future<void> pumpList(
      WidgetTester t,
      List<ScopePost> posts, {
      FeedFilter filter = FeedFilter.mine,
      double width = 360,
    }) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: CommunityPostList(filter: filter, grid: true),
              ),
            ),
          ),
          GoRoute(
            path: '/community/post/:id',
            builder: (_, s) =>
                Scaffold(body: Text('full post ${s.pathParameters['id']}')),
          ),
        ],
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [communityApiProvider.overrideWithValue(_FakeApi(posts))],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.pumpAndSettle();
    }

    for (final width in [360.0, 411.0]) {
      testWidgets('two square tiles to a row (phone $width wide)', (t) async {
        await pumpList(t, [
          for (var i = 0; i < 5; i++)
            _post('p$i', PostType.insight, 'Post number $i'),
        ], width: width);
        final tiles = find.byType(ScopePostTile);
        expect(tiles, findsNWidgets(5));
        final rects = [for (var i = 0; i < 5; i++) t.getRect(tiles.at(i))];
        for (final r in rects) {
          expect(r.width, closeTo(r.height, 0.5));
        }
        // 1st and 2nd share a row, the 3rd starts the next one.
        expect(rects[0].top, rects[1].top);
        expect(rects[1].left, greaterThan(rects[0].right));
        expect(rects[2].top, greaterThan(rects[0].bottom));
        expect(rects[2].left, rects[0].left);
        expect(rects[4].left, rects[0].left); // a lone last tile sits left
        // and the two together fill the width between the 16px margins
        expect(rects[1].right, closeTo(width - 16, 0.5));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('tapping a tile opens that post', (t) async {
      await pumpList(t, [
        _post('abc', PostType.ask, 'Which college?'),
        _post('def', PostType.tip, 'Sleep.'),
      ]);
      await t.tap(find.byType(ScopePostTile).last);
      await t.pumpAndSettle();
      expect(find.text('full post def'), findsOneWidget);
    });

    testWidgets('empty list still says so', (t) async {
      await pumpList(t, const [], filter: FeedFilter.saved);
      expect(find.byType(ScopePostTile), findsNothing);
      expect(find.textContaining('Nothing saved yet'), findsOneWidget);
    });
  });
}

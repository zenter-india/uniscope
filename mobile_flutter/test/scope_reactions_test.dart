import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/reaction_badge.dart';
import 'package:uniscope_mobile/features/home/feed/reactions_sheet.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart'
    show ScopePostCard, showReactionPicker;

/// Two people: Asha reacted "Guided me", Dev reacted "Honest take".
class _FakeApi extends CommunityApi {
  _FakeApi() : super(Dio());

  @override
  Future<
    ({Map<Reaction, int> counts, List<ReactionPerson> people, String? next})
  >
  reactions(String postId, {Reaction? reaction, String? cursor}) async {
    CommunityAuthor who(String name) => CommunityAuthor(
      id: name,
      displayName: name,
      role: 'ASPIRANT',
      detail: 'Medical aspirant',
    );
    final all = [
      ReactionPerson(user: who('Asha'), reaction: Reaction.guided),
      ReactionPerson(user: who('Dev'), reaction: Reaction.honest),
    ];
    return (
      counts: {Reaction.guided: 1, Reaction.honest: 1},
      people: reaction == null
          ? all
          : all.where((p) => p.reaction == reaction).toList(),
      next: null,
    );
  }
}

ScopePost _post(Map<String, dynamic> counts, {String? mine}) =>
    ScopePost.fromJson({
      'id': '1',
      'type': 'INSIGHT',
      'text': 'hi',
      'createdAt': '2030-01-01T00:00:00.000Z',
      'author': {
        'id': 'u',
        'displayName': 'A',
        'role': 'ASPIRANT',
        'detail': '',
      },
      'counts': counts,
      'myReaction': mine,
    });

void main() {
  test('the picker offers the eight Uniscope reactions, Spark first', () {
    expect(kPickerReactions.map((r) => r.label), [
      'Spark',
      'Clear view',
      'Guided me',
      'Got in',
      'Backed',
      'Been there',
      'Loved it',
      'Honest take',
    ]);
    expect(kPickerReactions.first, Reaction.helpful);
    expect(kPickerReactions.contains(Reaction.inspiring), isFalse);
  });

  test(
    'each reaction has its own colours, and an older Inspiring is a Spark',
    () {
      expect(
        kPickerReactions.map((r) => r.color).toSet().length,
        kPickerReactions.length,
      );
      expect(
        kPickerReactions.map((r) => r.tint).toSet().length,
        kPickerReactions.length,
      );
      expect(Reaction.inspiring.shown, Reaction.helpful);
      expect(Reaction.inspiring.label, 'Spark');
    },
  );

  test('every reaction maps to and from the server value', () {
    for (final r in Reaction.values) {
      expect(reactionFromWire(r.wire), r);
    }
    expect(Reaction.helpful.wire, 'HELPFUL');
    expect(Reaction.celebrate.wire, 'CELEBRATE'); // shown as "Got in"
    expect(Reaction.guided.wire, 'GUIDED');
    expect(Reaction.loved.wire, 'LOVED');
    expect(Reaction.honest.wire, 'HONEST');
    expect(reactionFromWire('NOPE'), isNull);
  });

  test('reads the new counts and the viewer\'s own reaction', () {
    final p = _post({
      'HELPFUL': 4,
      'INSIGHTFUL': 2,
      'SUPPORT': 1,
      'HONEST': 3,
    }, mine: 'INSIGHTFUL');
    expect(p.count(Reaction.insightful), 2);
    expect(p.totalReactions, 10);
    expect(p.myReaction, Reaction.insightful);
  });

  test('the top kinds are listed most used first, at most three', () {
    final p = _post({
      'HELPFUL': 1,
      'INSIGHTFUL': 5,
      'SUPPORT': 3,
      'CELEBRATE': 2,
    });
    expect(p.topReactions(), [
      Reaction.insightful,
      Reaction.support,
      Reaction.celebrate,
    ]);
    expect(p.topReactions(1), [Reaction.insightful]);
  });

  test('an older Inspiring counts as Spark', () {
    final p = _post({'HELPFUL': 2, 'INSPIRING': 3, 'SUPPORT': 4});
    expect(p.totalReactions, 9);
    expect(p.topReactions(), [Reaction.helpful, Reaction.support]);
    expect(Reaction.inspiring.shown, Reaction.helpful);
    expect(Reaction.inspiring.label, 'Spark');
  });

  testWidgets(
    'every reaction icon draws, small and large, with its name for screen readers',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              children: [
                for (final r in Reaction.values) ...[
                  ReactionBadge(r, size: 22),
                  ReactionBadge(r, size: 44),
                ],
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.byType(ReactionBadge),
        findsNWidgets(Reaction.values.length * 2),
      );
      expect(find.bySemanticsLabel('Honest take'), findsNWidgets(2));
      expect(find.bySemanticsLabel('Guided me'), findsNWidgets(2));
    },
  );

  testWidgets('the picker fits a narrow phone with all eight icons on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );
    showReactionPicker(
      ctx,
      const Rect.fromLTWH(24, 300, 44, 36),
      current: Reaction.helpful,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final badges = find.byType(ReactionBadge);
    expect(badges, findsNWidgets(8));
    for (final e in badges.evaluate()) {
      final box = e.renderObject! as RenderBox;
      final r = box.localToGlobal(Offset.zero) & box.size;
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(360));
    }
  });

  testWidgets(
    'touching an icon in the picker shows its name; letting go chooses it',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );
      Reaction? chosen;
      var done = false;
      showReactionPicker(ctx, const Rect.fromLTWH(24, 300, 44, 36)).then((r) {
        chosen = r;
        done = true;
      });
      await tester.pumpAndSettle();
      // No name shown until something is touched.
      expect(find.text('Got in'), findsNothing);

      final fourth = tester.getCenter(find.byType(ReactionBadge).at(3));
      final g = await tester.startGesture(fourth);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Got in'), findsOneWidget); // its name appears above it

      // Sliding to the next icon switches the name.
      await g.moveTo(tester.getCenter(find.byType(ReactionBadge).at(4)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Backed'), findsOneWidget);
      expect(find.text('Got in'), findsNothing);

      await g.up();
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(
        chosen,
        Reaction.support,
      ); // the one under the finger when it lifted
    },
  );

  testWidgets(
    'tapping the reaction button likes with Spark and opens the picker',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Reaction? reacted;
      final post = ScopePost.fromJson({
        'id': '1',
        'type': 'INSIGHT',
        'text': 'hello',
        'createdAt': '2030-01-01T00:00:00.000Z',
        'author': {
          'id': 'u',
          'displayName': 'Asha',
          'role': 'ASPIRANT',
          'detail': '',
        },
        'counts': <String, dynamic>{},
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ScopePostCard(
                post: post,
                onReact: (r) => reacted = r,
                onSave: () {},
                onShare: () {},
                onComments: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ReactionBadge), findsOneWidget); // just the button
      await tester.tap(find.byType(ReactionBadge));
      await tester.pumpAndSettle();
      expect(
        find.byType(ReactionBadge),
        findsNWidgets(9),
      ); // button + the eight in the picker
      expect(
        reacted,
        Reaction.helpful,
      ); // the tap itself already liked with Spark

      final gotIn = tester.getCenter(find.byType(ReactionBadge).at(4));
      await tester.tapAt(gotIn);
      await tester.pumpAndSettle();
      expect(reacted, Reaction.celebrate); // and the list lets them switch
    },
  );

  testWidgets('closing the list after a tap keeps the Spark like', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reactions = <Reaction?>[];
    final post = ScopePost.fromJson({
      'id': '1',
      'type': 'INSIGHT',
      'text': 'hello',
      'createdAt': '2030-01-01T00:00:00.000Z',
      'author': {
        'id': 'u',
        'displayName': 'Asha',
        'role': 'ASPIRANT',
        'detail': '',
      },
      'counts': <String, dynamic>{},
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ScopePostCard(
              post: post,
              onReact: reactions.add,
              onSave: () {},
              onShare: () {},
              onComments: () {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(ReactionBadge));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5)); // outside the list
    await tester.pumpAndSettle();
    expect(reactions, [Reaction.helpful]);
  });

  testWidgets('who reacted: one list, each person with the reaction they gave', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final post = _post({'GUIDED': 1, 'HONEST': 1});
    late BuildContext ctx;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [communityApiProvider.overrideWithValue(_FakeApi())],
        child: MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      ),
    );
    showReactionsSheet(ctx, post);
    await tester.pumpAndSettle();

    // The total in the header, then everybody in one list, no tabs.
    expect(find.text('2 reactions'), findsOneWidget);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Dev'), findsOneWidget);
    expect(find.textContaining('All'), findsNothing);
    // Each row says which reaction it was, and carries its icon on the avatar.
    expect(find.textContaining('Guided me'), findsOneWidget);
    expect(find.textContaining('Honest take'), findsOneWidget);
    // header stack (2 kinds) + one icon on each of the two avatars
    expect(find.byType(ReactionBadge), findsNWidgets(4));
  });

  testWidgets('reacting plays the pop and the total updates', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var post = _post({'HELPFUL': 2});
    late StateSetter setOuter;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (c, setState) {
              setOuter = setState;
              return ScopePostCard(
                post: post,
                onReact: (_) {},
                onSave: () {},
                onShare: () {},
                onComments: () {},
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('2'), findsOneWidget);

    // The viewer reacts: their reaction and the total change.
    setOuter(() => post = _post({'HELPFUL': 2, 'GUIDED': 1}, mine: 'GUIDED'));
    await tester.pump(); // starts the pop
    await tester.pump(const Duration(milliseconds: 200)); // mid-burst
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle(); // finishes, with nothing left running
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsNothing);

    // Taking it back plays no pop, and nothing breaks.
    setOuter(() => post = _post({'HELPFUL': 2}));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('2'), findsOneWidget);
  });

  test('no reactions means nothing to show', () {
    final p = _post({});
    expect(p.totalReactions, 0);
    expect(p.topReactions(), isEmpty);
  });
}

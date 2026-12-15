import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/core/network/notifications_api.dart';
import 'package:uniscope_mobile/features/home/feed/community_post_page.dart';
import 'package:uniscope_mobile/features/home/feed/home_cards.dart';
import 'package:uniscope_mobile/features/home/feed/scope_comments_sheet.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

Map<String, dynamic> _author(String name, {String role = 'ASPIRANT'}) => {
  'id': name.toLowerCase(),
  'displayName': name,
  'role': role,
  'detail': role == 'MENTOR' ? 'Medical' : 'Medical aspirant',
  'isVerified': role == 'MENTOR',
};

Map<String, dynamic> _comment(
  String id,
  String author,
  String text, {
  String role = 'ASPIRANT',
  bool answer = false,
  String? parentId,
  List<Map<String, dynamic>> replies = const [],
}) => {
  'id': id,
  'postId': 'p1',
  'parentId': parentId,
  'text': text,
  'createdAt': '2030-01-01T00:00:00.000Z',
  'author': _author(author, role: role),
  'mine': false,
  'canDelete': false,
  'isAnswer': answer,
  'replies': replies,
};

ScopePost _post({String type = 'ASK'}) => ScopePost.fromJson({
  'id': 'p1',
  'type': type,
  'text': 'Is the hostel food okay?',
  'createdAt': '2030-01-01T00:00:00.000Z',
  'author': _author('Kiran'),
  'commentCount': 3,
});

HomeHighlights _highlights({
  bool answer = false,
  int waiting = 0,
  bool mentor = false,
}) => HomeHighlights.fromJson({
  'questionOfDay': {'text': 'What surprised you most?', 'day': 1},
  'answerForYou': answer
      ? {
          'postId': 'p1',
          'question': 'Is the hostel food okay?',
          'answer': 'Mess food is decent.',
          'mentor': _author('Meera', role: 'MENTOR'),
        }
      : null,
  'mentorToMeet': mentor
      ? {'mentor': _author('Meera', role: 'MENTOR'), 'answers': 14}
      : null,
  'waiting': waiting > 0
      ? {
          'count': waiting,
          'sample': [
            {'id': 'q1', 'text': 'How is clinical exposure?'},
          ],
        }
      : null,
});

class _FakeApi extends CommunityApi {
  _FakeApi({this.comments_ = const [], this.postResult, this.postStatus})
    : super(Dio());
  final List<Map<String, dynamic>> comments_;
  final ScopePost? postResult;
  final int? postStatus;
  final sent = <({String text, String? parentId})>[];

  @override
  Future<({List<ScopeComment> comments, String? next})> comments(
    String postId, {
    String? cursor,
  }) async =>
      (comments: comments_.map(ScopeComment.fromJson).toList(), next: null);

  @override
  Future<ScopeComment> addComment(
    String postId,
    String text, {
    String? parentId,
  }) async {
    sent.add((text: text, parentId: parentId));
    return ScopeComment.fromJson(
      _comment('new', 'Kiran', text, parentId: parentId == null ? null : 'c1'),
    );
  }

  @override
  Future<List<String>> blockedWords() async => const [];

  @override
  Future<bool> isBanned() async => false;

  @override
  Future<ScopePost> post(String id) async {
    if (postStatus != null)
      throw CommunityException('Gone', status: postStatus);
    return postResult!;
  }
}

Widget _app(Widget child, _FakeApi api) => ProviderScope(
  overrides: [communityApiProvider.overrideWithValue(api)],
  child: MaterialApp(home: child),
);

void main() {
  group('home highlights', () {
    test('reads the role-based pieces from the server', () {
      final h = _highlights(answer: true, mentor: true);
      expect(h.question, 'What surprised you most?');
      expect(h.answerForYou!.mentor.displayName, 'Meera');
      expect(h.mentorToMeet!.answers, 14);
      expect(h.waiting, isNull);
      final w = _highlights(waiting: 3);
      expect(w.waiting!.count, 3);
      expect(w.waiting!.sample.single.id, 'q1');
    });

    test(
      'the big card is about waiting questions, then an answer, then the question',
      () {
        expect(
          heroKindOf(_highlights(waiting: 2, answer: true)),
          HeroKind.waiting,
        );
        expect(heroKindOf(_highlights(answer: true)), HeroKind.answer);
        expect(heroKindOf(_highlights()), HeroKind.question);
      },
    );
  });

  group('home cards', () {
    Widget hero(HomeHighlights h, List<String> log) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: HomeHeroCard(
            highlights: h,
            onReadAnswer: (id) => log.add('read:$id'),
            onAskMentor: () => log.add('ask'),
            onAnswerWaiting: (id) => log.add('waiting:$id'),
            onAnswerQuestion: () => log.add('question'),
          ),
        ),
      ),
    );

    testWidgets('the question of the day', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(hero(_highlights(), log));
      expect(find.text('Question of the day'), findsOneWidget);
      expect(find.text('What surprised you most?'), findsOneWidget);
      await tester.tap(find.text('Answer'));
      expect(log, ['question']);
    });

    testWidgets('an answer for an aspirant, one way forward', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(hero(_highlights(answer: true), log));
      expect(find.text('A mentor answered'), findsOneWidget);
      expect(find.text('Is the hostel food okay?'), findsOneWidget);
      expect(find.text('Mess food is decent.'), findsOneWidget);
      expect(find.text('Meera'), findsOneWidget);
      await tester.tap(find.text('Read'));
      expect(log, ['read:p1']);
    });

    testWidgets('questions waiting for a mentor', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(hero(_highlights(waiting: 3), log));
      expect(find.text('3 questions need an answer'), findsOneWidget);
      expect(find.text('How is clinical exposure?'), findsOneWidget);
      await tester.tap(find.text('Answer it'));
      expect(log, ['waiting:q1']);
      await tester.pumpWidget(hero(_highlights(waiting: 1), log));
      expect(find.text('1 question needs an answer'), findsOneWidget);
    });

    testWidgets('a mentor to meet: profile and chat', (tester) async {
      final log = <String>[];
      final meet = _highlights(mentor: true).mentorToMeet!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MentorToMeetCard(
              meet: meet,
              onProfile: () => log.add('profile'),
              onChat: () => log.add('chat'),
            ),
          ),
        ),
      );
      expect(find.text('Mentor to meet'), findsOneWidget);
      expect(
        find.textContaining('answered 14 questions lately'),
        findsOneWidget,
      );
      await tester.tap(find.text('View profile'));
      await tester.tap(find.text('Chat'));
      expect(log, ['profile', 'chat']);
    });
  });

  group('comments, replies and mentor answers', () {
    test('a comment carries its replies, answer flag and count', () {
      final c = ScopeComment.fromJson(
        _comment(
          'c1',
          'Meera',
          'Try the canteen.',
          role: 'MENTOR',
          answer: true,
          replies: [_comment('r1', 'Kiran', 'Thanks!', parentId: 'c1')],
        ),
      );
      expect(c.isAnswer, isTrue);
      expect(c.replies.single.isReply, isTrue);
      expect(c.replies.single.parentId, 'c1');
      expect(c.totalCount, 2);
      expect(c.isReply, isFalse);
    });

    testWidgets('the sheet marks the mentor answer and nests the reply', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _FakeApi(
        comments_: [
          _comment(
            'c1',
            'Meera',
            'Try the canteen too.',
            role: 'MENTOR',
            answer: true,
            replies: [
              _comment('r1', 'Kiran', 'What about weekends?', parentId: 'c1'),
            ],
          ),
          _comment('c2', 'Dev', 'I heard it is fine.'),
        ],
      );
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold(body: SizedBox());
            },
          ),
          api,
        ),
      );
      showScopeComments(ctx, _post());
      await tester.pumpAndSettle();

      expect(find.text('Mentor answer'), findsOneWidget); // only the mentor's
      expect(find.text('Try the canteen too.'), findsOneWidget);
      expect(find.text('What about weekends?'), findsOneWidget); // the reply
      expect(find.text('I heard it is fine.'), findsOneWidget);
      expect(
        find.text('Reply'),
        findsNWidgets(3),
      ); // on every comment and reply
      // An Ask post asks for an answer, not a comment.
      expect(find.text('Write an answer'), findsOneWidget);
    });

    testWidgets('replying sends the parent and puts the reply under it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _FakeApi(
        comments_: [
          _comment(
            'c1',
            'Meera',
            'Try the canteen too.',
            role: 'MENTOR',
            answer: true,
          ),
        ],
      );
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold(body: SizedBox());
            },
          ),
          api,
        ),
      );
      showScopeComments(ctx, _post());
      await tester.pumpAndSettle();
      expect(find.text('3 comments'), findsOneWidget);

      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      expect(find.text('Replying to Meera'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Thank you!');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();

      expect(api.sent.single.parentId, 'c1');
      expect(api.sent.single.text, 'Thank you!');
      expect(
        find.text('Thank you!'),
        findsOneWidget,
      ); // shown under Meera's answer
      expect(find.text('Replying to Meera'), findsNothing); // the bar is gone
      expect(find.text('4 comments'), findsOneWidget);
    });
  });

  group('single post page', () {
    testWidgets('shows the post a notification pointed to', (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          const CommunityPostPage(postId: 'p1'),
          _FakeApi(postResult: _post()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Post'), findsOneWidget); // the app bar
      expect(find.text('Is the hostel food okay?'), findsOneWidget);
      expect(find.text('Kiran'), findsOneWidget);
    });

    testWidgets('says so when the post is gone', (tester) async {
      await tester.pumpWidget(
        _app(const CommunityPostPage(postId: 'p1'), _FakeApi(postStatus: 404)),
      );
      await tester.pumpAndSettle();
      expect(find.text('This post is no longer available.'), findsOneWidget);
    });
  });

  group('community notifications', () {
    AppNotification n(Map<String, dynamic>? metadata) =>
        AppNotification.fromJson({
          'id': 'n1',
          'type': 'SYSTEM',
          'title': 'Anu commented on your post',
          'body': 'Thanks',
          'isRead': false,
          'metadata': metadata,
          'createdAt': '2030-01-01T00:00:00.000Z',
        });

    test('point to the post, and open comments for a comment or reply', () {
      final comment = n({
        'kind': 'community',
        'postId': 'p1',
        'commentId': 'c1',
      });
      expect(comment.communityPostId, 'p1');
      expect(comment.communityOpensComments, isTrue);
      final spark = n({'kind': 'community', 'postId': 'p1'});
      expect(spark.communityPostId, 'p1');
      expect(spark.communityOpensComments, isFalse);
    });

    test('other notifications are not community ones', () {
      expect(n({'sessionId': 's1'}).communityPostId, isNull);
      expect(n({'postId': 'p1'}).communityPostId, isNull); // no kind
      expect(n(null).communityPostId, isNull);
      expect(n(null).communityOpensComments, isFalse);
    });
  });
}

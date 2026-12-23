import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/core/network/mentors_api.dart';
import 'package:uniscope_mobile/core/network/reviews_api.dart';
import 'package:uniscope_mobile/core/theme/app_theme.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/profile/profile_page_parts.dart'
    show StoryAvatarRing;
import 'package:uniscope_mobile/features/sessions/session_list_screen.dart'
    show sessionsListProvider;
import 'package:uniscope_mobile/core/network/sessions_api.dart' show Session;
import 'package:uniscope_mobile/features/mentors/mentor_detail_screen.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

// A mentor's public page reads like their own Profile: photo with the numbers
// beside it, name and bio, the Chat / Call buttons right under, then a pinned
// switch between Posts and Reviews.

class _FakeAuth extends AuthController {
  _FakeAuth(this._user);
  final AuthUser _user;

  @override
  AuthState build() => AuthState(user: _user);
}

class _FakeCommunity extends CommunityApi {
  _FakeCommunity(this.posts, [this.stories = const []]) : super(Dio());
  final List<ScopePost> posts;
  final List<ScopePost> stories;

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
  }) async {
    if (type != PostType.story) return (posts: posts, next: null);
    // Like the server: a story list narrowed to one author when asked.
    return (
      posts: [
        for (final p in stories)
          if (authorId == null || p.author.id == authorId) p,
      ],
      next: null,
    );
  }
}

ScopePost _post(String id, String text) => ScopePost(
  id: id,
  type: PostType.tip,
  text: text,
  createdAt: DateTime(2026, 12, 8),
  author: const CommunityAuthor(
    id: 'men',
    displayName: 'Dr. Meera',
    role: 'MENTOR',
    detail: '',
  ),
  counts: const {Reaction.helpful: 2},
  commentCount: 0,
  mine: false,
  saved: false,
);

Mentor _mentor({
  bool available = true,
  double? rating = 4.8,
  int reviews = 2,
  String? bio = 'MD Paediatrics, happy to talk about NEET PG.',
}) => Mentor.fromJson({
  'id': 'men',
  'uniqueId': 'M11260000001',
  'displayName': 'Dr. Meera',
  'role': 'MENTOR',
  'pricePerMinuteMinor': 1000,
  'isAvailable': available,
  'isVerified': true,
  'stream': 'Medical',
  'qualification': 'MD/MS',
  'specialization': 'Paediatrics',
  'bio': bio,
  'languages': ['English', 'Hindi'],
  'availableDays': ['Morning', 'Evening'],
  'rating': rating,
  'reviewCount': reviews,
  'studentsHelped': 12,
  'university': {
    'id': 'u1',
    'name': 'AIIMS Delhi',
    'slug': 'aiims-delhi',
    'city': 'New Delhi',
    'state': 'Delhi',
  },
  'yearOfStudy': 3,
});

Future<void> _pump(
  WidgetTester t, {
  Mentor? mentor,
  List<ScopePost> posts = const [],
  List<ScopePost> stories = const [],
  UserRole viewerRole = UserRole.aspirant,
  Size size = const Size(412, 1100),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final shown = mentor ?? _mentor();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuth(
            AuthUser(id: 'me', role: viewerRole, displayName: 'Me'),
          ),
        ),
        mentorDetailProvider.overrideWith((ref, id) async => shown),
        mentorReviewsListProvider.overrideWith(
          (ref, id) async => [
            const MentorReview(
              id: 'r1',
              sessionId: 's1',
              mentorId: 'men',
              rating: 5,
              comment: 'Very clear advice on NEET PG.',
              createdAt: '2026-12-01T10:00:00.000Z',
            ),
          ],
        ),
        communityApiProvider.overrideWithValue(_FakeCommunity(posts, stories)),
        // The story viewer keeps the chats list loaded for its reply bar.
        sessionsListProvider.overrideWith((ref) async => const <Session>[]),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: MentorDetailScreen(mentorId: shown.id),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final l = FontLoader('Manrope');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      l.addFont(rootBundle.load('assets/fonts/Manrope-$w.ttf'));
    }
    await l.load();
  });

  testWidgets('the header shows the ID, the numbers, name, bio and chips', (
    t,
  ) async {
    await _pump(t);
    expect(find.text('@M11260000001'), findsOneWidget);
    expect(find.text('Dr. Meera'), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
    // Students helped, rating, reviews.
    expect(find.text('12'), findsOneWidget);
    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('Students'), findsOneWidget);
    expect(find.text('Rating'), findsOneWidget);
    expect(find.text('Reviews'), findsOneWidget);
    expect(
      find.text('MD Paediatrics, happy to talk about NEET PG.'),
      findsOneWidget,
    );
    expect(
      find.text('Medical \u00b7 MD/MS \u00b7 Paediatrics'),
      findsOneWidget,
    );
    expect(find.text('English, Hindi'), findsOneWidget);
    expect(find.textContaining('AIIMS Delhi'), findsOneWidget);
    expect(find.text('Usually free Morning \u00b7 Evening'), findsOneWidget);
  });

  testWidgets('a college whose name already has the place is not repeated', (
    t,
  ) async {
    final m = Mentor.fromJson({
      'id': 'men',
      'displayName': 'Dr. Meera',
      'role': 'MENTOR',
      'pricePerMinuteMinor': 1000,
      'university': {
        'id': 'u1',
        'name': 'All India Institute of Medical Sciences, Delhi',
        'slug': 'aiims-delhi',
        'city': 'New Delhi',
        'state': 'Delhi',
      },
    });
    await _pump(t, mentor: m);
    expect(
      find.text('All India Institute of Medical Sciences, Delhi'),
      findsOneWidget,
    );
  });

  testWidgets('Chat and Call sit in the header, under the bio', (t) async {
    await _pump(t);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Accepting calls'), findsOneWidget);
    // Chat and Call are above the Posts / Reviews switch, not in a bottom bar.
    final chatY = t.getTopLeft(find.text('Chat')).dy;
    final tabsY = t.getTopLeft(find.byKey(const ValueKey('pinned-tabs'))).dy;
    expect(chatY, lessThan(tabsY));
  });

  testWidgets('a mentor who is not taking calls shows "Calls off"', (t) async {
    await _pump(t, mentor: _mentor(available: false));
    expect(find.text('Calls off'), findsOneWidget);
    expect(find.text('Chat only'), findsOneWidget);
  });

  testWidgets('a mentor with no rating shows an empty star, not 0.0', (
    t,
  ) async {
    await _pump(t, mentor: _mentor(rating: null, reviews: 0));
    expect(find.text('0.0'), findsNothing);
    expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
    expect(find.text('Reviews'), findsNWidgets(2)); // the stat and the tab
  });

  testWidgets('no bio means no empty gap, just the chips', (t) async {
    await _pump(t, mentor: _mentor(bio: null));
    expect(find.text('Dr. Meera'), findsOneWidget);
    expect(
      find.text('Medical \u00b7 MD/MS \u00b7 Paediatrics'),
      findsOneWidget,
    );
  });

  testWidgets('Posts is the first tab and shows their posts', (t) async {
    await _pump(
      t,
      posts: [
        _post('p1', 'Start NCERT biology early'),
        _post('p2', 'Mock tests'),
      ],
    );
    expect(find.byKey(const ValueKey('mentor-posts')), findsOneWidget);
    expect(find.text('Posts'), findsOneWidget);
    expect(find.text('Reviews \u00b7 2'), findsOneWidget);
  });

  testWidgets('no posts yet says so inside the tab', (t) async {
    await _pump(t);
    expect(find.text('No posts yet'), findsOneWidget);
  });

  testWidgets('tapping Reviews switches the tab and shows the reviews', (
    t,
  ) async {
    await _pump(t);
    await t.tap(find.text('Reviews \u00b7 2'));
    await t.pumpAndSettle();
    expect(find.text('Very clear advice on NEET PG.'), findsOneWidget);
    expect(find.text('No posts yet'), findsNothing);
  });

  testWidgets('tapping the rating number jumps to the reviews', (t) async {
    await _pump(t);
    await t.tap(find.text('4.8'));
    await t.pumpAndSettle();
    expect(find.text('Very clear advice on NEET PG.'), findsOneWidget);
  });

  testWidgets('the Posts / Reviews switch stays pinned while scrolling', (
    t,
  ) async {
    await _pump(
      t,
      posts: [for (var i = 0; i < 12; i++) _post('p$i', 'Post number $i')],
    );
    final before = t.getTopLeft(find.byKey(const ValueKey('pinned-tabs'))).dy;
    await t.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await t.pumpAndSettle();
    final after = t.getTopLeft(find.byKey(const ValueKey('pinned-tabs'))).dy;
    expect(after, lessThan(before));
    // It sticks just under the app bar instead of scrolling away.
    expect(after, lessThan(120));
    expect(find.text('Posts'), findsOneWidget);
  });

  group('story on the photo', () {
    ScopePost story(String authorId, String text) => ScopePost(
      id: 's-$authorId',
      type: PostType.story,
      text: text,
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      author: CommunityAuthor(
        id: authorId,
        displayName: 'Dr. Meera',
        role: 'MENTOR',
        detail: '',
      ),
    );

    bool ringShown(WidgetTester t) =>
        t.widget<StoryAvatarRing>(find.byType(StoryAvatarRing)).hasStory;

    testWidgets('a mentor with a live story has the ring, and tapping the '
        'photo plays it', (t) async {
      await _pump(t, stories: [story('men', 'Ward round this morning')]);
      expect(ringShown(t), isTrue);
      await t.tap(find.byKey(const Key('mentor-photo')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 600));
      expect(
        find.textContaining('Ward round this morning', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('with no story there is no ring and the photo does nothing', (
      t,
    ) async {
      await _pump(t);
      expect(ringShown(t), isFalse);
      await t.tap(find.byKey(const Key('mentor-photo')));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byType(StoryAvatarRing), findsOneWidget);
      expect(find.text('Posts'), findsOneWidget);
    });

    testWidgets('someone else\'s story does not put the ring on this mentor', (
      t,
    ) async {
      await _pump(t, stories: [story('another', 'Not this mentor')]);
      expect(ringShown(t), isFalse);
    });
  });

  testWidgets('a long name and long chips do not overflow a narrow phone', (
    t,
  ) async {
    final long = Mentor.fromJson({
      'id': 'men',
      'displayName': 'Dr. Meera Venkataraghavan Subramaniam-Iyer',
      'role': 'MENTOR',
      'pricePerMinuteMinor': 1000,
      'isVerified': true,
      'stream': 'Engineering and Technology',
      'qualification': 'Master of Technology',
      'specialization': 'Computer Science and Engineering (Data Science)',
      'languages': ['English', 'Hindi', 'Tamil', 'Telugu', 'Kannada'],
    });
    await _pump(t, mentor: long, size: const Size(320, 900));
    expect(t.takeException(), isNull);
    expect(find.textContaining('Venkataraghavan'), findsOneWidget);
  });
}

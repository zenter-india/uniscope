import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/mentor_stories.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/profile/profile_page_parts.dart';

// Tapping your own photo on Profile plays your story when you have one (the
// camera badge still changes the photo); with no story it changes the photo.

ProfileHeader _header({
  required bool hasStory,
  required VoidCallback onStory,
  required VoidCallback onEditAvatar,
}) => ProfileHeader(
  name: 'Asha',
  avatarUrl: null,
  isMentor: false,
  isVerified: false,
  hasStory: hasStory,
  onStoryTap: onStory,
  chips: const [],
  bio: 'Second year',
  uniqueId: 'A1126000001',
  menuDot: false,
  onMenu: () {},
  onEditAvatar: onEditAvatar,
  onEdit: () {},
  secondaryLabel: 'Refer and earn',
  onSecondary: () {},
  stats: const [ProfileStat('3', 'Calls')],
  onShare: () {},
);

ScopePost _story(
  String id,
  String text, {
  required bool mine,
  int hoursAgo = 1,
  String authorId = 'me',
}) => ScopePost(
  id: id,
  type: PostType.story,
  text: text,
  createdAt: DateTime.now().subtract(Duration(hours: hoursAgo)),
  author: CommunityAuthor(
    id: authorId,
    displayName: 'Asha',
    role: 'ASPIRANT',
    detail: '',
  ),
  mine: mine,
);

void main() {
  group('Profile photo', () {
    Future<(int, int)> tapAndCount(
      WidgetTester tester, {
      required bool hasStory,
      required Finder target,
    }) async {
      var stories = 0;
      var edits = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: _header(
                hasStory: hasStory,
                onStory: () => stories++,
                onEditAvatar: () => edits++,
              ),
            ),
          ),
        ),
      );
      await tester.tap(target);
      return (stories, edits);
    }

    testWidgets('with a story, tapping the photo plays the story', (t) async {
      final r = await tapAndCount(
        t,
        hasStory: true,
        target: find.byKey(const Key('profile-photo')),
      );
      expect(r, (1, 0));
    });

    testWidgets('with a story, the camera badge still changes the photo', (
      t,
    ) async {
      final r = await tapAndCount(
        t,
        hasStory: true,
        target: find.byKey(const Key('profile-photo-badge')),
      );
      expect(r, (0, 1));
    });

    testWidgets('without a story, tapping the photo changes it', (t) async {
      final r = await tapAndCount(
        t,
        hasStory: false,
        target: find.byKey(const Key('profile-photo')),
      );
      expect(r, (0, 1));
    });
  });

  group('story lists', () {
    test('a ring needs a loaded list with at least one story in it', () {
      expect(hasStory(const AsyncData(<ScopePost>[])), isFalse);
      expect(hasStory(AsyncData([_story('s1', 'Hello', mine: true)])), isTrue);
      expect(hasStory(const AsyncLoading<List<ScopePost>>()), isFalse);
    });

    test('own and per-mentor stories are asked for directly, not read from '
        'the shared Home page', () async {
      final api = _RecordingCommunity();
      final c = ProviderContainer(
        overrides: [communityApiProvider.overrideWithValue(api)],
      );
      addTearDown(c.dispose);

      final own = await c.read(ownStoriesProvider.future);
      expect(own.map((p) => p.id), ['mine-new']);
      expect(api.calls.last, 'story mine=true author=null');

      final theirs = await c.read(storiesByProvider('men').future);
      expect(theirs.map((p) => p.id), ['men-new']);
      expect(api.calls.last, 'story mine=false author=men');
    });

    testWidgets('openOwnStory plays my story full screen', (t) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            ownStoriesProvider.overrideWith(
              (ref) async => [_story('s2', 'My day on campus', mine: true)],
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                // The Profile screen watches this for the ring, which is also
                // what keeps the story list loaded for the tap.
                ref.watch(ownStoriesProvider.select(hasStory));
                return Scaffold(
                  body: TextButton(
                    onPressed: () => openOwnStory(context, ref),
                    child: const Text('open'),
                  ),
                );
              },
            ),
          ),
        ),
      );
      // Let the story list load, then open the viewer.
      await t.pump();
      await t.pump();
      await t.tap(find.text('open'));
      // The viewer fades in and then draws the first slide.
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 600));
      expect(
        find.textContaining('My day on campus', findRichText: true),
        findsOneWidget,
      );
    });
  });
}

/// A community API that answers story lists like the server: only my stories
/// for `mine`, only one mentor's for `author`, and (on the Home page) neither,
/// plus one story older than a day that must be dropped.
class _RecordingCommunity extends CommunityApi {
  _RecordingCommunity() : super(Dio());
  final calls = <String>[];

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
    calls.add('${type?.name} mine=$mine author=$authorId');
    final old = _story('old', 'Yesterday', mine: true, hoursAgo: 30);
    final posts = mine
        ? [_story('mine-new', 'Mine', mine: true), old]
        : authorId != null
        ? [_story('men-new', 'Theirs', mine: false, authorId: authorId)]
        : <ScopePost>[];
    return (posts: posts, next: null);
  }
}

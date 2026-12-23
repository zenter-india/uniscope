import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

ScopePost _story(String id, String text, {required bool mine}) => ScopePost(
  id: id,
  type: PostType.story,
  text: text,
  createdAt: DateTime.now().subtract(const Duration(hours: 1)),
  author: const CommunityAuthor(
    id: 'me',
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

  group('own story', () {
    test('only a story of mine counts, not someone else\'s', () {
      expect(
        hasOwnStory(AsyncData([_story('s1', 'Hello', mine: false)])),
        isFalse,
      );
      expect(
        hasOwnStory(
          AsyncData([
            _story('s1', 'Hello', mine: false),
            _story('s2', 'My day', mine: true),
          ]),
        ),
        isTrue,
      );
      expect(hasOwnStory(const AsyncLoading<List<ScopePost>>()), isFalse);
    });

    testWidgets('openOwnStory plays only my story full screen', (t) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            storyPostsProvider.overrideWith(
              (ref) async => [
                _story('s1', 'Someone else', mine: false),
                _story('s2', 'My day on campus', mine: true),
              ],
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                // The Profile screen watches this for the ring, which is also
                // what keeps the story list loaded for the tap.
                ref.watch(storyPostsProvider.select(hasOwnStory));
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
      expect(
        find.textContaining('Someone else', findRichText: true),
        findsNothing,
      );
    });
  });
}

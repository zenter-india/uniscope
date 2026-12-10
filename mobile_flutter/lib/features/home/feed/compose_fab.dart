import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/app_widgets.dart' show showAppSnackBar;
import 'community_feed_controller.dart';
import 'mentor_stories.dart' show storyPostsProvider;
import 'scope_composer.dart';
import 'scope_post.dart';
import 'story_composer.dart';

/// Opens the composer for [type] and puts the new post at the top of the Home
/// feed. [hint] replaces the placeholder text (used for the question of the
/// day, so the question is what you see while writing your answer).
Future<void> composeFromHome(
  BuildContext context,
  WidgetRef ref, {
  PostType type = PostType.insight,
  String? hint,
}) async {
  if (ref.read(communityBannedProvider).value ?? false) {
    showAppSnackBar(context, "You can't post in the community right now.");
    return;
  }
  final user = ref.read(authControllerProvider).user;
  final name = user?.displayName ?? 'You';
  // A story has its own maker (a campus moment), not the post composer.
  final post = type == PostType.story
      ? await showStoryComposer(context, mentor: user?.role == UserRole.mentor)
      : await showScopeComposer(
          context,
          author: name,
          initialType: type,
          hint: hint,
        );
  if (post == null || !context.mounted) return;
  if (post.type == PostType.story) {
    // A story lives in the circles for a day, not in the feed.
    ref.invalidate(storyPostsProvider);
    showAppSnackBar(context, 'Story added. It disappears after 24 hours.');
    return;
  }
  ref.read(communityFeedProvider(FeedFilter.all).notifier).upsert(post);
  showAppSnackBar(context, 'Posted to the community.');
}

/// The round pencil button at the top left of Home. Tapping it opens the post
/// composer straight away; the kind of post (Insight, Ask, Tip, Poll) is chosen
/// inside it. A story is added from the "+" on "Your story".
class CreatePostButton extends ConsumerWidget {
  const CreatePostButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      label: 'Create a post',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => composeFromHome(context, ref),
        child: Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primaryDark,
            boxShadow: [
              BoxShadow(
                color: Color(0x4D2E6B78),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.edit_rounded, size: 21, color: Colors.white),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../mentors/mentor_list_screen.dart' show startChatWithMentor;
import 'community_feed_controller.dart' show FeedFilter;
import 'community_post_list.dart' show CommunityPostList;
import 'compose_fab.dart';
import 'home_cards.dart';
import 'mentor_stories.dart';
import 'scope_post.dart';
import 'scope_post_card.dart' show MiniLens;

/// The Home community feed (UNI-41), under the compact header:
///  - one big card at the top, chosen by who is looking (an answer for an
///    aspirant, questions waiting for a mentor, otherwise the question of the
///    day),
///  - "From the community": everyone's text posts and polls with reactions,
///    comments and replies, ranked for the viewer's stream,
///  - a few cards spaced down the feed (question of the day, a mentor to meet).
/// Posts are started from the "Ask or share" bar above the feed (see [ComposeBar]).
class HomeFeed extends ConsumerWidget {
  const HomeFeed({super.key, this.anchorKey, this.showMentors = false});

  /// Lets another part of Home scroll to the feed.
  final GlobalKey? anchorKey;

  /// Show the "Mentors for you" row under the top card (the aspirant's Home).
  final bool showMentors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hl = ref.watch(homeHighlightsProvider);
    final h = hl.asData?.value;

    void openPost(String id, {bool comments = true}) =>
        context.push('/community/post/$id${comments ? '?comments=1' : ''}');

    void answerQuestion(String question) =>
        composeFromHome(context, ref, type: PostType.story, hint: question);

    // Cards spaced down the feed, one every few posts. The question of the day
    // is already a card in the strip at the top, so it is not repeated here.
    final extras = <Widget>[
      if (h?.mentorToMeet != null)
        MentorToMeetCard(
          meet: h!.mentorToMeet!,
          onProfile: () =>
              context.push('/mentors/${h.mentorToMeet!.mentor.id}'),
          onChat: () =>
              startChatWithMentor(context, ref, h.mentorToMeet!.mentor.id),
        ),
    ];
    final inserts = <int, Widget>{
      for (var i = 0; i < extras.length; i++) 2 + i * 3: extras[i],
    };

    return Column(
      key: anchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Mentors first, then the swipeable highlight strip under them.
        if (showMentors) ...[
          const MentorStoriesRow(),
          const SizedBox(height: 18),
        ],
        if (hl.isLoading && h == null)
          const HomeHeroSkeleton()
        else if (h != null)
          HomeHeroCard(
            highlights: h,
            onReadAnswer: openPost,
            onAskMentor: () =>
                composeFromHome(context, ref, type: PostType.ask),
            onAnswerWaiting: openPost,
            onAnswerQuestion: () => answerQuestion(h.question),
          ),
        const SizedBox(height: 20),
        const Row(
          children: [
            MiniLens(color: AppColors.primaryDark, size: 20),
            SizedBox(width: 8),
            Text(
              'From the community',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const ComposeBar(),
        const SizedBox(height: AppSpacing.md),
        CommunityPostList(filter: FeedFilter.all, inserts: inserts),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/community_api.dart'
    show communityBannedProvider, homeHighlightsProvider;
import '../../core/network/users_api.dart';
import '../mentors/mentor_list_screen.dart'
    show kNoMentorFilters, mentorsListProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../referrals/refer_home_card.dart';
import 'feed/community_feed_controller.dart';

import 'feed/home_feed.dart';
import 'feed/home_header.dart';
import 'feed/mentor_stories.dart' show storyPostsProvider;

/// The aspirant's Home: a compact greeting, one card about what matters today
/// (an answer for you, or the question of the day), the community feed (UNI-41)
/// and the Refer & Earn card. A lens "+" button starts a post.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final displayName = ref.watch(authControllerProvider).user?.displayName;
    final firstName = displayName?.split(' ').first;
    final myProfile = ref.watch(myProfileProvider).asData?.value;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F7),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(communityBannedProvider);
          ref.invalidate(homeHighlightsProvider);
          ref.invalidate(storyPostsProvider);
          ref.invalidate(mentorsListProvider(kNoMentorFilters));
          await ref
              .read(communityFeedProvider(FeedFilter.all).notifier)
              .refresh();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HomeTopBar(
                greeting: _greeting,
                firstName: firstName,
                displayName: displayName,
                avatarUrl: myProfile?.avatarUrl,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  4,
                  AppSpacing.md,
                  96,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const HomeFeed(showMentors: true),
                    const SizedBox(height: AppSpacing.lg),
                    const ReferHomeCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

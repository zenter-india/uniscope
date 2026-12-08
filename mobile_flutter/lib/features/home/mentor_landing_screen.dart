import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/community_api.dart'
    show communityBannedProvider, homeHighlightsProvider;
import '../../core/network/users_api.dart' show myProfileProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../referrals/refer_home_card.dart';
import 'feed/community_feed_controller.dart';
import 'feed/home_feed.dart';
import 'feed/home_header.dart';
import 'feed/mentor_impact_card.dart';

/// Mentor's Home tab: the same layout as the aspirant's (compact greeting, one
/// card about what matters today, the community feed (UNI-41) and Refer & Earn),
/// with the Calls switch in the header. For a mentor the big card is the
/// questions waiting for an answer.
class MentorLandingScreen extends ConsumerStatefulWidget {
  const MentorLandingScreen({super.key});

  @override
  ConsumerState<MentorLandingScreen> createState() =>
      _MentorLandingScreenState();
}

class _MentorLandingScreenState extends ConsumerState<MentorLandingScreen> {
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
    final myAvatarUrl = ref.watch(myProfileProvider).asData?.value.avatarUrl;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F7),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(communityBannedProvider);
          ref.invalidate(homeHighlightsProvider);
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
                avatarUrl: myAvatarUrl,
                trailing: const MentorCallsToggleChip(),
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
                    const MentorImpactCard(),
                    const SizedBox(height: AppSpacing.md),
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/community_api.dart' show communityBannedProvider;
import '../../core/network/users_api.dart' show myProfileProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../referrals/refer_home_card.dart';
import 'feed/community_feed_controller.dart';
import 'feed/home_feed.dart';
import 'feed/home_sections.dart';

/// Mentor's Home tab: the same layout as the aspirant's — campus header,
/// the community feed (UNI-41) and Refer & Earn — with the
/// mentor's own destinations and the Calls switch in the header.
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
      backgroundColor: const Color(0xFFFBFAFF),
      body: RefreshIndicator(
        color: kFeedPurple,
        onRefresh: () async {
          ref.invalidate(communityBannedProvider);
          await ref.read(communityFeedProvider(FeedFilter.all).notifier).refresh();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HomeHero(
                greeting: _greeting,
                firstName: firstName,
                displayName: displayName,
                avatarUrl: myAvatarUrl,
                headline: 'Your mentoring\nspace',
                trailing: const MentorCallsToggleChip(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  22,
                  AppSpacing.md,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HomeFeed(
                      displayName: displayName,
                      avatarUrl: myAvatarUrl,
                      colleges: const [],
                      mentors: const [],
                    ),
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

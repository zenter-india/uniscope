import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/universities_api.dart'
    show University, topCollegesForMentorProvider;
import '../../core/network/users_api.dart' show myProfileProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../mentors/mentor_reviews_screen.dart' show myMentorReviewsProvider;
import '../referrals/refer_home_card.dart';
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import '../../core/network/community_api.dart' show communityBannedProvider;
import 'feed/community_feed_controller.dart';
import 'feed/home_feed.dart';
import 'feed/home_sections.dart';
import 'mentor_home_screen.dart' show mentorDashboardStatsProvider;

/// Mentor's Home tab: the same Home layout as the aspirant's — campus header,
/// shortcuts, a stats overview, the next booked call, recommended colleges and
/// the community feed — with the mentor's own numbers and destinations.
class MentorLandingScreen extends ConsumerStatefulWidget {
  const MentorLandingScreen({super.key});

  @override
  ConsumerState<MentorLandingScreen> createState() =>
      _MentorLandingScreenState();
}

class _MentorLandingScreenState extends ConsumerState<MentorLandingScreen> {
  final _feedKey = GlobalKey();

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _scrollToFeed() {
    final ctx = _feedKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = ref.watch(authControllerProvider).user?.displayName;
    final firstName = displayName?.split(' ').first;
    final myAvatarUrl = ref.watch(myProfileProvider).asData?.value.avatarUrl;
    final stats = ref.watch(mentorDashboardStatsProvider).asData?.value;
    final sessions = ref.watch(sessionsListProvider).asData?.value ?? const [];
    final colleges =
        ref.watch(topCollegesForMentorProvider).asData?.value ??
        const <University>[];

    String rupees(int minor) => '\u20B9${minor ~/ 100}';

    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      body: RefreshIndicator(
        color: kFeedPurple,
        onRefresh: () async {
          ref.invalidate(mentorDashboardStatsProvider);
          ref.invalidate(myMentorReviewsProvider);
          ref.invalidate(topCollegesForMentorProvider);
          ref.invalidate(sessionsListProvider);
          ref.invalidate(communityBannedProvider);
          await ref.read(communityFeedProvider.notifier).refresh();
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
                    HomeShortcuts(
                      items: [
                        ShortcutItem('Discover', Icons.school_rounded, const Color(0xFFEAE2FF), kFeedPurple, () => context.go('/colleges')),
                        ShortcutItem('Reviews', Icons.star_rounded, const Color(0xFFFFE5D6), const Color(0xFFD9622B), () => context.push('/profile/reviews')),
                        ShortcutItem('Sessions', Icons.event_rounded, const Color(0xFFD8F3E7), const Color(0xFF1F8F66), () => context.go('/chats')),
                        ShortcutItem('Wallet', Icons.account_balance_wallet_rounded, const Color(0xFFDCEBFF), const Color(0xFF2F6FD6), () => context.go('/dashboard')),
                        ShortcutItem('Community', Icons.groups_rounded, const Color(0xFFFFDCEB), const Color(0xFFC93D82), _scrollToFeed),
                      ],
                    ),
                    const SizedBox(height: 26),
                    HomeStats(
                      title: 'Your overview',
                      stats: [
                        StatItem(Icons.check_circle_rounded, const Color(0xFFEAE2FF), kFeedPurple, '${stats?.totalSessionsCount ?? 0}', 'Sessions completed'),
                        StatItem(Icons.star_rounded, const Color(0xFFFFE5D6), const Color(0xFFD9622B), stats?.rating == null ? '-' : stats!.rating!.toStringAsFixed(1), 'Average rating'),
                        StatItem(Icons.payments_rounded, const Color(0xFFD8F3E7), const Color(0xFF1F8F66), rupees(stats?.weeklyEarningsMinor ?? 0), 'Earned this week'),
                      ],
                    ),
                    const SizedBox(height: 26),
                    UpcomingSessionCard(sessions: sessions, isMentor: true),
                    const SizedBox(height: 26),
                    RecommendedColleges(colleges: colleges),
                    const SizedBox(height: 26),
                    HomeFeed(
                      anchorKey: _feedKey,
                      displayName: displayName,
                      avatarUrl: myAvatarUrl,
                      colleges: colleges,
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

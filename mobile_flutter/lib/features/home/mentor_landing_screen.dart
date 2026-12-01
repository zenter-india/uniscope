import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/mentors_api.dart' show MentorDashboardRecentSession;
import '../../core/network/reviews_api.dart';
import '../../core/network/sessions_api.dart' show sessionsApiProvider;
import '../../core/network/universities_api.dart'
    show University, topCollegesForMentorProvider;
import '../../core/network/users_api.dart' show myProfileProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../mentors/mentor_reviews_screen.dart' show myMentorReviewsProvider;
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import '../universities/university_review_screen.dart'
    show CollegeReviewPromptBanner;
import '../sessions/session_status.dart';
import 'mentor_home_screen.dart' show mentorDashboardStatsProvider;
import '../referrals/refer_home_card.dart';
import 'feed/home_feed.dart';

/// Mentor's Home tab — kept as the original rich overview (greeting,
/// Today's Overview stats, Recent Sessions, Reviews, support banner), per
/// explicit request to revert Home specifically after the Dashboard tab was
/// introduced alongside it. Yes, this overlaps with Dashboard's content —
/// that's intentional, not an oversight.
class MentorLandingScreen extends ConsumerWidget {
  const MentorLandingScreen({super.key});

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayName = ref.watch(authControllerProvider).user?.displayName;
    final firstName = displayName?.split(' ').first;
    final myAvatarUrl = ref.watch(myProfileProvider).asData?.value.avatarUrl;
    final statsAsync = ref.watch(mentorDashboardStatsProvider);
    final reviewsAsync = ref.watch(myMentorReviewsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(mentorDashboardStatsProvider);
          ref.invalidate(myMentorReviewsProvider);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFEDE7FF), AppColors.background],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md,
                          0,
                        ),
                        child: Row(
                          children: [
                            Image.asset(
                              'assets/logo/uniscope_icon.png',
                              width: 30,
                              height: 30,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Uniscope',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: AppFont.xxl,
                                  fontWeight: AppFont.extraBold,
                                  color: AppColors.logoNavy,
                                ),
                              ),
                            ),
                            const MentorCallsToggleChip(),
                            const SizedBox(width: AppSpacing.sm),
                            if (displayName != null)
                              Material(
                                color: Colors.transparent,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => context.go('/profile'),
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.35,
                                        ),
                                        width: 2,
                                      ),
                                    ),
                                    child: AppAvatar(
                                      name: displayName,
                                      size: 34,
                                      solid: true,
                                      avatarUrl: myAvatarUrl,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.sm,
                          AppSpacing.md,
                          AppSpacing.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    firstName == null
                                        ? _greeting
                                        : '$_greeting, $firstName!',
                                    style: const TextStyle(
                                      fontSize: AppFont.xl,
                                      fontWeight: AppFont.extraBold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    "Here's an overview of your mentoring activity",
                                    style: TextStyle(
                                      fontSize: AppFont.sm,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const NotificationBell(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CollegeReviewPromptBanner(),
                    // Community feed: stories, create post, filters, posts.
                    HomeFeed(
                      displayName: displayName,
                      avatarUrl: myAvatarUrl,
                      colleges:
                          ref.watch(topCollegesForMentorProvider).asData?.value ??
                          const <University>[],
                      mentors: const [],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // UNI-43 Refer & Earn — near the top, so it is seen the
                    // moment Home opens.
                    const ReferHomeCard(
                      margin: EdgeInsets.only(bottom: AppSpacing.lg),
                    ),
                    const Text(
                      "Today's Overview",
                      style: TextStyle(
                        fontSize: AppFont.lg,
                        fontWeight: AppFont.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    statsAsync.when(
                      loading: () => const Column(
                        children: [SkeletonCard(), SkeletonCard()],
                      ),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (stats) => Column(
                        children: [
                          _StatRow(
                            left: _StatTile(
                                  value: '${stats.todaysSessionsCount}',
                                  label: "Today's Sessions",
                                  icon: Icons.calendar_today_rounded,
                                  color: AppColors.primary,
                                ),
                            right: _StatTile(
                                  value: '${stats.minutesConsultedToday} min',
                                  label: 'Minutes Consulted',
                                  icon: Icons.timer_outlined,
                                  color: AppColors.primary,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _StatRow(
                            left: _StatTile(
                                  value:
                                      '₹${stats.todaysEarningsRupees.toStringAsFixed(0)}',
                                  label: "Today's Earnings",
                                  icon: Icons.payments_rounded,
                                  color: AppColors.success,
                                ),
                            right: _StatTile(
                                  value:
                                      '₹${stats.weeklyEarningsRupees.toStringAsFixed(0)}',
                                  label: 'Weekly Earnings',
                                  icon: Icons.account_balance_wallet_rounded,
                                  color: AppColors.warning,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _StatRow(
                            left: _StatTile(
                                  value:
                                      stats.rating?.toStringAsFixed(1) ?? '—',
                                  label: 'Average Rating',
                                  icon: Icons.star_rounded,
                                  color: AppColors.warning,
                                ),
                            right: _StatTile(
                                  value: '${stats.totalSessionsCount}',
                                  label: 'Sessions Completed',
                                  icon: Icons.task_alt_rounded,
                                  color: AppColors.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                    // Top Colleges For You — colleges in the mentor's own
                    // stream ranked by rating (server-side), with an
                    // alphabetical fallback so the rail always populates,
                    // same as the aspirant Home. `isEmpty` now only hits
                    // when the catalogue has no matching active college.
                    ref
                        .watch(topCollegesForMentorProvider)
                        .maybeWhen(
                          data: (colleges) => colleges.isEmpty
                              ? const SizedBox.shrink()
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: AppSpacing.lg),
                                    const SectionHeader(
                                      title: 'Top Colleges For You',
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    SizedBox(
                                      height: 150,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: colleges.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(
                                              width: AppSpacing.sm,
                                            ),
                                        itemBuilder: (_, i) => _TopCollegeCard(
                                          university: colleges[i],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                          orElse: () => const SizedBox.shrink(),
                        ),
                    const SizedBox(height: AppSpacing.lg),
                    SectionHeader(
                      title: 'Recent Sessions',
                      onSeeAll: () => context.go('/chats'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    statsAsync.when(
                      loading: () => const SkeletonCard(),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (stats) => stats.recentSessions.isEmpty
                          ? const EmptyState(
                              icon: Icons.event_busy_rounded,
                              title: 'No sessions yet',
                              message: 'Completed sessions will show up here.',
                            )
                          : Column(
                              children: stats.recentSessions
                                  .map((s) => _RecentSessionCard(session: s))
                                  .toList(),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SectionHeader(
                      title: 'Your Starboard',
                      onSeeAll: () => context.push('/profile/reviews'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    reviewsAsync.when(
                      loading: () => const SkeletonCard(),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (reviews) => reviews.isEmpty
                          ? const EmptyState(
                              icon: Icons.star_outline_rounded,
                              title: 'No reviews yet',
                              message:
                                  'Reviews from aspirants will appear here.',
                            )
                          : Column(
                              children: reviews
                                  .take(3)
                                  .map((r) => _ReviewCard(review: r))
                                  .toList(),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      onTap: () => context.push('/help'),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Need Help?',
                                  style: TextStyle(
                                    fontSize: AppFont.md,
                                    fontWeight: AppFont.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Chat with our support team anytime.',
                                  style: TextStyle(
                                    fontSize: AppFont.xs,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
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

/// Two stat tiles side by side, forced to the same height. A plain `Row`
/// centres its children, so a tile whose label wraps to two lines ("Minutes
/// Consulted", "Sessions Completed" on a narrow phone) grew taller than its
/// one-line neighbour and the right column looked bigger than the left
/// (real screenshot). `IntrinsicHeight` + `stretch` gives both tiles the
/// taller one's height whichever side wraps.
class _StatRow extends StatelessWidget {
  const _StatRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: right),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: AppFont.lg,
                    fontWeight: AppFont.extraBold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
        ],
      ),
    );
  }
}

class _RecentSessionCard extends ConsumerWidget {
  const _RecentSessionCard({required this.session});

  final MentorDashboardRecentSession session;

  /// A completed **call**'s own session id is not a chat thread — pushing
  /// it into `/chats/room` directly (the old behaviour) made that screen
  /// treat the ended call as an unaccepted chat, stuck forever on "Waiting
  /// for your mentor to accept…". Find-or-create the real chat with this
  /// student instead, same as `_MentorStudentRow._openChat`'s pattern; a
  /// row that's already a CHAT session can just use its own id.
  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    if (!session.isCall) {
      context.push('/chats/room', extra: {'sessionId': session.id});
      return;
    }
    try {
      final chat = await ref
          .read(sessionsApiProvider)
          .startChatWithStudent(session.aspirantId);
      ref.invalidate(sessionsListProvider);
      if (!context.mounted) return;
      context.push('/chats/room', extra: {'sessionId': chat.id});
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, 'Could not open chat: $e');
    }
  }

  String get _typeLabel => session.isCall ? 'Call' : 'Chat';

  /// Manual formatting — this project has no `intl` dependency, so a
  /// hand-rolled "Sep 4, 3:20 PM" beats pulling in a package for one label.
  String? get _whenLabel {
    final endedAt = session.endedAt;
    if (endedAt == null) return null;
    final local = endedAt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'AM' : 'PM';
    return '${months[local.month - 1]} ${local.day}, $hour12:$minute $period';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final when = _whenLabel;
    final statusView = sessionStatusViewOf(
      statusWire: session.status,
      isCall: session.isCall,
      isMentor: true,
    );
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      onTap: () => _openChat(context, ref),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: session.aspirantDisplayName, size: 40),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.aspirantDisplayName,
                  style: const TextStyle(
                    fontSize: AppFont.md,
                    fontWeight: AppFont.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      session.isCall
                          ? Icons.call_rounded
                          : Icons.chat_bubble_outline_rounded,
                      size: 12,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        when == null ? _typeLabel : '$_typeLabel · $when',
                        style: const TextStyle(
                          fontSize: AppFont.xs,
                          color: AppColors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusChip(label: statusView.label, color: statusView.color),
              const SizedBox(height: 4),
              Text(
                '₹${session.earnedRupees.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: AppFont.md,
                  fontWeight: AppFont.bold,
                  color: AppColors.success,
                ),
              ),
              Text(
                '${session.billedMinutes} min',
                style: const TextStyle(
                  fontSize: AppFont.xs,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});

  final MentorReview review;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(5, (i) {
              return Icon(
                i < review.rating
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                size: 16,
                color: AppColors.warning,
              );
            }),
          ),
          if (review.comment != null && review.comment!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              review.comment!,
              style: const TextStyle(
                fontSize: AppFont.sm,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fixed-width card for the mentor Home "Top Colleges For You" rail. Unlike
/// the aspirant's `_CollegeSpotlightCard`, this one shows the rating — the
/// rail is ranked by it, so hiding it would bury the reason a college is
/// here.
class _TopCollegeCard extends StatelessWidget {
  const _TopCollegeCard({required this.university});

  final University university;

  @override
  Widget build(BuildContext context) {
    final rating = university.rating;
    return SizedBox(
      width: 150,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: AppShadows.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(
            '/colleges/detail',
            extra: {
              'universitySlug': university.slug,
              'universityName': university.name,
            },
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 54,
                width: double.infinity,
                color: AppColors.primaryLight,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.account_balance_rounded,
                  size: 26,
                  color: AppColors.primaryDark,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 32,
                      child: Text(
                        university.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: AppFont.bold,
                          color: AppColors.textPrimary,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (university.stream != null)
                          Expanded(
                            child: Text(
                              university.stream!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: AppFont.semibold,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        if (rating != null) ...[
                          const Icon(
                            Icons.star_rounded,
                            size: 12,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '${rating.toStringAsFixed(1)} (${university.reviewCount})',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: AppFont.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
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

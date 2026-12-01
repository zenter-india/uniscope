import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/mentors_api.dart';
import '../../core/network/sessions_api.dart';
import '../../core/network/universities_api.dart';
import '../../core/network/users_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../auth/auth_background.dart' show authBrandTeal;
import '../calls/call_overlay.dart' show CallOverlayController;
import '../mentors/mentor_list_screen.dart';
import '../profile/profile_options.dart' show kStreamOptions;
import '../sessions/call_time_windows.dart' show isScheduledCallJoinableNow;
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import '../universities/stream_visuals.dart';
import '../referrals/refer_home_card.dart';
import 'feed/home_feed.dart';
import '../universities/university_list_screen.dart'
    show collegeStateFilterProvider;

/// Statuses that still need the aspirant's attention — used to surface a
/// mentor in the Home "Pick up where you left off" strip.
const _homeActiveStatuses = {
  SessionStatus.pending,
  SessionStatus.accepted,
  SessionStatus.ringing,
  SessionStatus.inProgress,
};

/// Ranks a mentor list for the "Top mentors for you" rail — call-available
/// mentors first (same rule as the Mentors tab, 2026-09-14), then by rating
/// within each group. An unrated mentor sorts last, not to a 0.0 average
/// (which would wrongly outrank a mentor with a genuinely low real rating),
/// then review count breaks ties between mentors of the same rating.
List<Mentor> _topMentors(List<Mentor> mentors, {int take = 8}) {
  int byRating(Mentor a, Mentor b) {
    final ratingA = a.rating ?? -1;
    final ratingB = b.rating ?? -1;
    if (ratingA != ratingB) return ratingB.compareTo(ratingA);
    return b.reviewCount.compareTo(a.reviewCount);
  }

  final available = mentors.where((m) => m.isAvailable).toList()
    ..sort(byRating);
  final rest = mentors.where((m) => !m.isAvailable).toList()..sort(byRating);
  return [...available, ...rest].take(take).toList();
}

/// Fallback for the "Top colleges for you" rail when the real ranked list
/// (below) is empty — e.g. nothing in the aspirant's stream has been
/// reviewed yet. Alphabetical, since the plain catalogue has no ranking
/// signal of its own, matching how the Colleges tab lists them.
List<University> _collegesForYouFallback(
  List<University> universities, {
  int take = 8,
}) {
  final sorted = [...universities]..sort((a, b) => a.name.compareTo(b.name));
  return sorted.take(take).toList();
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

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
    final universitiesAsync = ref.watch(universitiesListProvider);
    final mentorsAsync = ref.watch(mentorsListProvider(kNoMentorFilters));
    final sessionsAsync = ref.watch(sessionsListProvider);
    final myProfile = ref.watch(myProfileProvider).asData?.value;
    final myState = myProfile?.state;
    final myAvatarUrl = myProfile?.avatarUrl;
    // Real rating-ranked colleges in the aspirant's own stream (2026-09-07 —
    // was alphabetical; this is the same backend endpoint the mentor Home
    // rail already used). Falls back to the plain alphabetical set below
    // when empty (no stream yet, or nothing in it reviewed yet) so the rail
    // isn't just blank for a new user.
    final rankedCollegesAsync = ref.watch(topCollegesForMentorProvider);

    // Same deferred-default pattern as the Mentors/Discover tabs' Stream
    // pill: personalize by the stream chosen at signup, as long as it's a
    // value this filter actually understands.
    final myStream = myProfile?.stream;
    final effectiveStream =
        (myStream != null && kStreamOptions.contains(myStream))
        ? myStream
        : null;
    final personalizedMentorFilters = effectiveStream == null
        ? null
        : (
            stream: effectiveStream,
            qualification: null,
            specialization: null,
            language: null,
          );
    final streamMentorsAsync = personalizedMentorFilters == null
        ? null
        : ref.watch(mentorsListProvider(personalizedMentorFilters));

    // "Top mentors for you": the stream-filtered list once we know it and
    // it isn't empty, otherwise the plain discovery list — so a stream
    // with no mentors yet (or an aspirant who hasn't set one) never leaves
    // the rail blank. Either way the result is ranked by rating, which the
    // backend's own ordering (createdAt desc) doesn't do.
    final streamMentors = streamMentorsAsync?.asData?.value ?? const [];
    final topMentors = _topMentors(
      streamMentors.isNotEmpty
          ? streamMentors
          : mentorsAsync.asData?.value ?? const [],
    );

    // "Colleges for you": the student's stream filtered out of the catalogue
    // already fetched below for "Keep Exploring" — no extra request. Falls
    // back to the whole catalogue when the stream is unknown or has none.
    final allColleges = universitiesAsync.asData?.value ?? const [];
    final streamColleges = effectiveStream == null
        ? const <University>[]
        : allColleges.where((u) => u.stream == effectiveStream).toList();
    final rankedColleges = rankedCollegesAsync.asData?.value ?? const [];
    final collegesForYou = rankedColleges.isNotEmpty
        ? rankedColleges.take(8).toList()
        : _collegesForYouFallback(
            streamColleges.isNotEmpty ? streamColleges : allColleges,
          );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: authBrandTeal,
        onRefresh: () async {
          ref.invalidate(universitiesListProvider);
          ref.invalidate(mentorsListProvider(kNoMentorFilters));
          ref.invalidate(topCollegesForMentorProvider);
          if (personalizedMentorFilters != null) {
            ref.invalidate(mentorsListProvider(personalizedMentorFilters));
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Canopy ─────────────────────────────────────────────
              // Pale mint → page-background wash (the header colour from the
              // approved screenshot). The sheet pull-up / curve below is
              // deliberately unchanged. Header text/icons are dark so they
              // read on the pale fill.
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFEDE7FF), AppColors.background],
                  ),
                ),
                padding: EdgeInsets.only(
                  top: MediaQuery.of(context).padding.top,
                  // Trailing space the sheet is pulled up over, so the
                  // rounded corners sit on the fill rather than on itself.
                  bottom: AppSpacing.md + AppRadius.xl,
                ),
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              children: [
                                // Dark navy logo mark reads directly on the
                                // pale wash — no white chip needed anymore.
                                Image.asset(
                                  'assets/logo/uniscope_icon.png',
                                  width: 34,
                                  height: 34,
                                  fit: BoxFit.contain,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Flexible(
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
                              ],
                            ),
                          ),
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
                                      color: AppColors.border,
                                      width: 2,
                                    ),
                                  ),
                                  child: AppAvatar(
                                    name: displayName,
                                    size: 40,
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
                        AppSpacing.md,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Shrink-to-fit instead of ellipsizing — at
                                // AppFont.xxl/extraBold, "Good morning, "
                                // alone eats most of the width on a narrow
                                // device, so a real device report showed a
                                // long name truncated down to 2 letters
                                // ("Good morning, He…"). Scaling the whole
                                // line down keeps the full name legible on
                                // one line instead of hiding almost all of
                                // it behind an ellipsis.
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text.rich(
                                    TextSpan(
                                      // Split style, matching the
                                      // screenshot: dark greeting prefix +
                                      // teal first name, at the larger xxl
                                      // size.
                                      children: firstName == null
                                          ? [TextSpan(text: _greeting)]
                                          : [
                                              TextSpan(text: '$_greeting, '),
                                              TextSpan(
                                                text: firstName,
                                                style: const TextStyle(
                                                  color: kFeedPurple,
                                                ),
                                              ),
                                            ],
                                    ),
                                    style: const TextStyle(
                                      fontSize: AppFont.xxl,
                                      fontWeight: AppFont.extraBold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'What are you looking for today?',
                                  style: const TextStyle(
                                    fontSize: AppFont.xs,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const NotificationBell(color: AppColors.textPrimary),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: GestureDetector(
                        onTap: () => context.go('/colleges'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.full),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: kFeedPurple,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              const Expanded(
                                child: Text(
                                  'Search universities...',
                                  style: TextStyle(
                                    fontSize: AppFont.sm,
                                    color: AppColors.textMuted,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ─── Sheet: opaque, pulled up over the canopy's foot ─────
              // Wrapped in a Stack (2026-09-07 per request) so a small
              // glowing handle bar can sit right on the seam between the
              // canopy and this sheet — a clearer boundary than the plain
              // rounded corner alone gave.
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: double.infinity,
                    transform: Matrix4.translationValues(0, -AppRadius.xl, 0),
                    constraints: BoxConstraints(
                      minHeight: MediaQuery.of(context).size.height * 0.62,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(AppRadius.xl),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.xl,
                    ),
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Community feed: stories, create post, filters, posts.
                    HomeFeed(
                      displayName: displayName,
                      avatarUrl: myAvatarUrl,
                      colleges: collegesForYou,
                      mentors: topMentors,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // UNI-43 Refer & Earn — first thing under the header, so
                    // it is seen the moment Home opens.
                    const ReferHomeCard(
                      margin: EdgeInsets.only(bottom: AppSpacing.lg),
                    ),
                    const Text(
                      'Quick actions',
                      style: TextStyle(
                        fontSize: AppFont.md,
                        fontWeight: AppFont.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          // State, not GPS: most government seats are
                          // state-quota, so the aspirant's own state is the
                          // filter that actually affects where they can get
                          // in. Falls back to the plain list until
                          // onboarding has captured a state.
                          child: _QuickCard(
                            label: myState ?? 'All Colleges',
                            sub: myState != null
                                ? 'In your state'
                                : 'Browse every college',
                            icon: Icons.place_outlined,
                            onTap: () {
                              ref
                                  .read(collegeStateFilterProvider.notifier)
                                  .set(myState != null);
                              context.go('/colleges');
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _QuickCard(
                            label: 'Find Mentors',
                            sub: 'Expert Guidance',
                            icon: Icons.school_rounded,
                            onTap: () => context.go('/mentors'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _QuickCard(
                            label: 'Saved Mentors',
                            sub: 'Your shortlist',
                            icon: Icons.favorite_border_rounded,
                            onTap: () => context.push('/mentors/saved'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _QuickCard(
                            label: 'Saved Colleges',
                            sub: 'Favorites',
                            icon: Icons.bookmark_outline_rounded,
                            onTap: () => context.push('/colleges/saved'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SectionHeader(
                      title: 'Top colleges for you',
                      accentColor: authBrandTeal,
                      onSeeAll: () => context.go('/colleges'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    universitiesAsync.when(
                      loading: () => const SizedBox(
                        height: 172,
                        child: Row(
                          children: [
                            Expanded(child: SkeletonCard()),
                            SizedBox(width: AppSpacing.sm),
                            Expanded(child: SkeletonCard()),
                          ],
                        ),
                      ),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (_) => collegesForYou.isEmpty
                          ? const SizedBox.shrink()
                          : SizedBox(
                              height: 172,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: collegesForYou.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: AppSpacing.sm),
                                itemBuilder: (_, i) => _CollegeSpotlightCard(
                                  university: collegesForYou[i],
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // ─── Top mentors for you ──────────────────────────
                    SectionHeader(
                      title: 'Top mentors for you',
                      accentColor: authBrandTeal,
                      onSeeAll: () => context.go('/mentors'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    mentorsAsync.when(
                      loading: () => const SizedBox(
                        height: 206,
                        child: Row(
                          children: [
                            Expanded(child: SkeletonCard()),
                            SizedBox(width: AppSpacing.sm),
                            Expanded(child: SkeletonCard()),
                          ],
                        ),
                      ),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (_) => topMentors.isEmpty
                          ? const SizedBox.shrink()
                          : SizedBox(
                              height: 206,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: topMentors.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: AppSpacing.sm),
                                itemBuilder: (_, i) =>
                                    _MentorSpotlightCard(mentor: topMentors[i]),
                              ),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // ─── Pick up where you left off ───────────────────
                    // Sits below Top mentors (per request). Only renders
                    // when there's an open chat or a live/pending call —
                    // otherwise it takes no space.
                    sessionsAsync.maybeWhen(
                      orElse: () => const SizedBox.shrink(),
                      data: (sessions) {
                        final active = _activeByMentor(sessions);
                        if (active.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeader(
                              title: 'Pick up where you left off',
                              accentColor: authBrandTeal,
                              onSeeAll: () => context.go('/chats'),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            for (final s in active.take(3))
                              _ActiveSessionRow(session: s),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                        );
                      },
                    ),
                    SectionHeader(
                      title: 'Keep Exploring',
                      accentColor: authBrandTeal,
                      onSeeAll: () => context.go('/colleges'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    universitiesAsync.when(
                      loading: () => const Column(
                        children: [SkeletonCard(), SkeletonCard()],
                      ),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (universities) => Column(
                        children: universities.take(3).map((u) {
                          return _CollegeCard(
                            name: u.name,
                            sub: [
                              if (u.stream != null) u.stream!,
                              [u.city, u.state]
                                  .where((v) => v != null && v.isNotEmpty)
                                  .join(', '),
                            ].where((s) => s.isNotEmpty).join(' · '),
                            onTap: () => context.push(
                              '/colleges/detail',
                              extra: {
                                'universitySlug': u.slug,
                                'universityName': u.name,
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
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
                                  'Visit the Help Centre or chat with our team.',
                                  style: TextStyle(
                                    fontSize: AppFont.xs,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
                  // Glowing handle bar marking the canopy/sheet seam.
                  Positioned(
                    top: -AppRadius.xl - 6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 56,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.65),
                              blurRadius: 14,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({
    required this.label,
    required this.icon,
    required this.onTap,
    this.sub,
  });

  final String label;
  final String? sub;
  final IconData icon;
  final VoidCallback onTap;

  // Every quick-action icon uses the logo navy — one uniform accent, not
  // a per-card mix.
  static const _accent = AppColors.logoNavy;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: _accent),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: AppFont.xs,
                    fontWeight: AppFont.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub!,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CollegeCard extends StatelessWidget {
  const _CollegeCard({
    required this.name,
    required this.sub,
    required this.onTap,
  });

  final String name;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: const Icon(
              Icons.account_balance_rounded,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: AppFont.md,
                    fontWeight: AppFont.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: const TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
            size: 22,
          ),
        ],
      ),
    );
  }
}

/// Newest still-open session per mentor (chat open, or a live/pending
/// call), newest first — backs the Home "Pick up where you left off" strip.
List<Session> _activeByMentor(List<Session> sessions) {
  final byMentor = <String, Session>{};
  for (final s in sessions) {
    if (!_homeActiveStatuses.contains(s.status)) continue;
    final existing = byMentor[s.mentorId];
    if (existing == null || s.requestedAt.compareTo(existing.requestedAt) > 0) {
      byMentor[s.mentorId] = s;
    }
  }
  return byMentor.values.toList()
    ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
}

/// One "Pick up where you left off" row — mentor, a one-line status with a
/// state dot, and a single action (Join a joinable call / View a pending
/// call / Open a chat). Tapping the row opens that mentor's chat thread.
class _ActiveSessionRow extends ConsumerWidget {
  const _ActiveSessionRow({required this.session});
  final Session session;

  (String, Color) _status() {
    final isCall = session.type == 'AUDIO_CALL';
    switch (session.status) {
      case SessionStatus.pending:
        return isCall
            ? ('Call requested', AppColors.warning)
            : ('Chat starting…', AppColors.warning);
      case SessionStatus.ringing:
        return ('Call connecting…', AppColors.warning);
      case SessionStatus.accepted:
        return isCall
            ? ('Ready to join', AppColors.primary)
            : ('Chat is open', AppColors.primary);
      case SessionStatus.inProgress:
        return isCall
            ? ('Call in progress', AppColors.primary)
            : ('Chatting now', AppColors.primary);
      default:
        return ('Active', AppColors.primary);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCall = session.type == 'AUDIO_CALL';
    // Real incident, 2026-10-03: this used to be true for any
    // accepted/ringing/in-progress call with no regard for a scheduled
    // call's confirmedFor — every other Join button in the app (session
    // list, the call-request watcher) checks isScheduledCallJoinableNow
    // first; this one didn't, so tapping it could open the call screen
    // hours before a scheduled slot, which then self-timed-out as a
    // NO_ANSWER a couple of minutes later. See the 2026-10-03 CLAUDE.md
    // entry for the full incident writeup.
    final joinableNow = isCall
        ? isScheduledCallJoinableNow(
            session.confirmedFor,
            alreadyLive: session.status == SessionStatus.inProgress,
          )
        : false;
    final joinable =
        isCall &&
        joinableNow &&
        (session.status == SessionStatus.accepted ||
            session.status == SessionStatus.ringing ||
            session.status == SessionStatus.inProgress);
    final (label, dotColor) = _status();

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      onTap: () => startChatWithMentor(context, ref, session.mentorId),
      child: Row(
        children: [
          AppAvatar(
            name: session.mentorName,
            size: 40,
            avatarUrl: session.mentorAvatarUrl,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.mentorName,
                  style: const TextStyle(
                    fontSize: AppFont.md,
                    fontWeight: AppFont.bold,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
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
          const SizedBox(width: AppSpacing.xs),
          _MiniButton(
            label: joinable
                ? 'Join'
                : isCall
                ? 'View'
                : 'Open',
            onTap: () {
              if (joinable) {
                CallOverlayController.instance.open(session.id);
              } else if (isCall) {
                startChatWithMentor(context, ref, session.mentorId);
              } else {
                context.push('/chats/room', extra: {'sessionId': session.id});
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Fixed-width mentor card for the Home "Top mentors for you" rail — a
/// tinted hero with the portrait + a Verified tick, then name, college,
/// rating (or a New tag) and a "Start free chat" action. Tapping the hero
/// opens the mentor's profile; the button starts a free chat.
class _MentorSpotlightCard extends ConsumerWidget {
  const _MentorSpotlightCard({required this.mentor});

  final Mentor mentor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtitle = mentor.university?.name ?? mentor.stream ?? 'Mentor';

    return SizedBox(
      width: 176,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: AppShadows.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => context.push('/mentors/${mentor.id}'),
              child: Container(
                height: 82,
                color: AppColors.primaryLight,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: AppAvatar(
                        name: mentor.displayName,
                        size: 54,
                        avatarUrl: mentor.avatarUrl,
                      ),
                    ),
                    if (mentor.isVerified)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.verified_rounded,
                            size: 13,
                            color: AppColors.verified,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mentor.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: AppFont.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (mentor.rating != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${mentor.rating!.toStringAsFixed(1)} (${mentor.reviewCount})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: AppFont.semibold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: const Text(
                        'NEW',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: AppFont.bold,
                          letterSpacing: 0.4,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: _MiniButton(
                      label: 'Chat',
                      onTap: () => startChatWithMentor(context, ref, mentor.id),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fixed-width college card for the Home "Colleges for you" rail — same
/// visual language as [_MentorSpotlightCard]: a tinted hero, then the
/// college name, its stream, and its city/state.
class _CollegeSpotlightCard extends StatelessWidget {
  const _CollegeSpotlightCard({required this.university});

  final University university;

  @override
  Widget build(BuildContext context) {
    // Per-stream glyph (a stethoscope for Medical, a tooth for Dental, etc.
    // — see stream_visuals.dart). One uniform palette across every college
    // card — the header's pale mint (primaryLight) behind the glyph in the
    // brand green — rather than a per-stream hue, so the rail reads as one
    // surface with the rest of the screen.
    final visual = streamVisualFor(university.stream);

    // Fills the rail's fixed height so every card is the same size — the
    // name always reserves up to two lines so shorter names don't shrink
    // the card. A star rating row shows when the college has reviews (the
    // ranked "top-for-mentor" feed carries it; the browse fallback leaves
    // it null and the row is simply omitted).
    //
    // The rail height (172, see the two call sites above) intentionally
    // carries real headroom over this card's worst-case content height —
    // a real device report showed the rating row clipped/bleeding past
    // the card's rounded bottom edge for a two-line college name. Root
    // cause: the name used to sit in a hardcoded `SizedBox(height: 32)`,
    // which clips at exactly 32 *logical* pixels regardless of the
    // device's text-scale setting — this app clamps text scale to
    // 0.9–1.2x (see main.dart), and at the high end two 13px lines need
    // closer to 37px, silently starving the rating row of the space the
    // fixed rail height assumed it had. Letting the name size naturally
    // (still capped at maxLines: 2 + ellipsis) means the column's real
    // height reflects the actual scaled text instead of an under-budgeted
    // constant, and the wider rail gives real margin either way.
    return SizedBox(
      width: 176,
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
                height: 60,
                width: double.infinity,
                color: AppColors.primaryLight,
                alignment: Alignment.center,
                child: streamGlyph(visual, size: 28, color: AppColors.primary),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      university.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: AppFont.bold,
                        color: AppColors.textPrimary,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (university.stream != null) university.stream!,
                        university.state,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // This rail is pinned to a fixed height (172, sized for
                    // the worst-case 2-line name — see the doc comment
                    // above), so every card is force-stretched to fill it
                    // regardless of its own content height. Omitting the
                    // rating row outright for an unreviewed college (the
                    // alphabetical fallback, see home_screen's own
                    // top-for-mentor fallback note) left a big empty gap
                    // between the subtitle and the card's bottom edge —
                    // reported from a screenshot. Reserving the row's exact
                    // height either way (invisible rather than omitted) keeps
                    // every card the same visual height with no leftover
                    // dead space.
                    Opacity(
                      opacity: university.rating == null ? 0 : 1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            university.rating == null
                                ? '0.0 (0)'
                                : '${university.rating!.toStringAsFixed(1)} (${university.reviewCount})',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: AppFont.semibold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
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

/// Small tinted action button — used by the Home "Pick up where you left
/// off" rows and the mentor spotlight card.
class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: AppFont.xs,
              fontWeight: AppFont.bold,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

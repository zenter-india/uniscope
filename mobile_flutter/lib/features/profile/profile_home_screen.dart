import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/college_wishlist_api.dart';
import '../home/feed/community_feed_controller.dart'
    show FeedFilter, communityFeedProvider;
import '../home/feed/compose_fab.dart' show composeFromHome;
import '../home/feed/scope_post.dart' show PostType;
import '../home/mentor_home_screen.dart' show mentorDashboardStatsProvider;
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import 'profile_scope_card.dart';
import '../home/feed/community_post_list.dart' show CommunityPostsPage;
import '../../core/referrals/referral_nudges.dart';
import '../../core/sharing/share_impact_nudge.dart';
import '../../core/network/university_reviews_api.dart'
    show hasReviewedUniversityProvider;
import '../../core/network/users_api.dart';
import '../../core/network/wishlist_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../sharing/impact/share_impact_screen.dart';
import '../universities/university_review_screen.dart'
    show CollegeReviewPromptBanner, openUniversityReview;

(String, Color) _verificationPresentation(String? status) {
  switch (status) {
    case 'VERIFIED':
      return ('Verified', AppColors.verified);
    case 'SUBMITTED':
    case 'UNDER_REVIEW':
      return ('Pending review', AppColors.info);
    case 'REJECTED':
      return ('Resubmit needed', AppColors.error);
    default:
      return ('Unverified', AppColors.warning);
  }
}

class ProfileHomeScreen extends ConsumerWidget {
  const ProfileHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final myProfileAsync = ref.watch(myProfileProvider);
    final displayName = (user?.displayName.isNotEmpty ?? false)
        ? user!.displayName
        : 'Student';
    final isMentor = user?.role == UserRole.mentor;
    final roleLabel = isMentor ? 'Mentor' : 'Aspirant';
    final savedColleges = ref.watch(savedCollegeIdsProvider).value?.length ?? 0;
    final savedMentors = ref.watch(savedMentorIdsProvider).value?.length ?? 0;
    // Verification proves a mentor's college identity to aspirants booking
    // them — aspirants aren't vetted for anything, so this whole section
    // (status chip + Get Verified prompt) only applies to mentors.
    final verificationStatus = myProfileAsync.asData?.value.verificationStatus;
    final (statusLabel, statusColor) = _verificationPresentation(
      verificationStatus,
    );
    final isVerified = verificationStatus == 'VERIFIED';
    final profile = myProfileAsync.asData?.value;

    // "Your Scope": the next things that make this profile stand out.
    final hasPosted = ref
        .watch(communityFeedProvider(FeedFilter.mine))
        .posts
        .isNotEmpty;
    final universityId = profile?.universityId;
    final reviewed =
        isMentor &&
        universityId != null &&
        (ref.watch(hasReviewedUniversityProvider(universityId)).asData?.value ??
            false);
    final sessionCount = isMentor
        ? ref
                  .watch(mentorDashboardStatsProvider)
                  .asData
                  ?.value
                  .totalSessionsCount ??
              0
        : ref.watch(sessionsListProvider).asData?.value.length ?? 0;
    VoidCallback shareFirstPost() =>
        () => composeFromHome(context, ref, type: PostType.tip);
    final scopeSteps = isMentor
        ? [
            ScopeStep(
              label: 'Get verified',
              hint: 'Upload your college ID so aspirants can trust you.',
              done: isVerified,
              onTap: () => context.go('/profile/verification'),
            ),
            ScopeStep(
              label: 'Review your college',
              hint: 'Share what it is really like. It also switches Calls on.',
              done: reviewed,
              onTap: !isVerified || universityId == null
                  ? () => context.go('/profile/verification')
                  : () => openUniversityReview(
                      context,
                      ref,
                      universityId: universityId,
                      universityName: profile?.universityName ?? 'Your college',
                      asMentorOwnCollege: true,
                    ),
            ),
            ScopeStep(
              label: 'Turn on Calls',
              hint: 'Use the switch below to start earning from calls.',
              done: profile?.isMentorAvailable ?? false,
            ),
            ScopeStep(
              label: 'Share your first post',
              hint: 'A Tip or an Insight helps aspirants get to know you.',
              done: hasPosted,
              onTap: shareFirstPost(),
            ),
            ScopeStep(
              label: 'Complete your first session',
              hint: 'It happens when an aspirant chats with or books you.',
              done: sessionCount > 0,
            ),
          ]
        : [
            ScopeStep(
              label: 'Pick your stream',
              hint: 'So we can suggest the right mentors and colleges.',
              done: (profile?.stream ?? '').isNotEmpty,
              onTap: () => context.go('/profile/edit'),
            ),
            ScopeStep(
              label: 'Save a college',
              hint: 'Tap the heart on a college you like.',
              done: savedColleges > 0,
              onTap: () => context.go('/colleges'),
            ),
            ScopeStep(
              label: 'Save a mentor',
              hint: 'Keep mentors you want to talk to.',
              done: savedMentors > 0,
              onTap: () => context.go('/mentors'),
            ),
            ScopeStep(
              label: 'Talk to a mentor',
              hint: 'Send a message or book a short call.',
              done: sessionCount > 0,
              onTap: () => context.go('/mentors'),
            ),
            ScopeStep(
              label: 'Share your first post',
              hint: 'Ask a question or share what you learned.',
              done: hasPosted,
              onTap: shareFirstPost(),
            ),
          ];
    final heroSubtitle = [
      if (isMentor) profile?.universityName,
      if (isMentor) profile?.stream,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        // Student (aspirant) profile drops the logo chip per explicit
        // request — mentor keeps it, matching the rest of the mentor-side
        // screens that still show it in the app bar.
        leading: isMentor
            ? Padding(
                padding: const EdgeInsets.all(10),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Image.asset(
                    'assets/logo/uniscope_icon.png',
                    fit: BoxFit.contain,
                  ),
                ),
              )
            : null,
        title: const Text('Profile'),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  children: [
                    ProfileHero(
                      name: displayName,
                      avatarUrl: myProfileAsync.asData?.value.avatarUrl,
                      uniqueId: myProfileAsync.asData?.value.uniqueId,
                      subtitle: heroSubtitle,
                      onEditAvatar: () => context.push('/profile/avatar'),
                      chips: [
                        HeroChip(label: roleLabel),
                        if (isMentor)
                          HeroChip(label: statusLabel, dot: statusColor),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ProfileScopeCard(steps: scopeSteps, mentor: isMentor),
                    if (isMentor) ...[
                      const SizedBox(height: AppSpacing.md),
                      const CollegeReviewPromptBanner(),
                      const MentorAvailabilityCard(),
                    ] else ...[
                      const SizedBox(height: AppSpacing.md),
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            _Stat(
                              value: '$savedColleges',
                              label: 'Saved Colleges',
                              onTap: () => context.push('/colleges/saved'),
                            ),
                            const _StatDivider(),
                            _Stat(
                              value: '$savedMentors',
                              label: 'Saved Mentors',
                              onTap: () => context.push('/mentors/saved'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _MenuRow(
                            icon: Icons.edit_rounded,
                            label: 'Profile Details',
                            onTap: () => context.go('/profile/edit'),
                          ),
                          _MenuRow(
                            icon: Icons.article_outlined,
                            label: 'My posts',
                            onTap: () => CommunityPostsPage.open(
                              context,
                              FeedFilter.mine,
                            ),
                          ),
                          _MenuRow(
                            icon: Icons.bookmark_border_rounded,
                            label: 'Saved posts',
                            onTap: () => CommunityPostsPage.open(
                              context,
                              FeedFilter.saved,
                            ),
                          ),
                          if (isMentor)
                            _MenuRow(
                              icon: Icons.verified_user_rounded,
                              label: 'Verification',
                              onTap: () => context.go('/profile/verification'),
                            ),
                          if (isMentor)
                            _MenuRow(
                              icon: Icons.star_rounded,
                              label: 'Your Reviews',
                              onTap: () => context.push('/profile/reviews'),
                            ),
                          if (isMentor)
                            _MenuRow(
                              icon: Icons.ios_share_rounded,
                              label: 'Share your impact',
                              tag: ref.watch(shareImpactIsNewProvider)
                                  ? 'NEW'
                                  : null,
                              onTap: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => const ShareImpactScreen(),
                                ),
                              ),
                            ),
                          // Only a VERIFIED mentor has a real, id-checked
                          // universityId (see VerificationService.review's
                          // link) — that's also exactly the same eligibility
                          // the backend enforces for posting a review of it
                          // (see UniversityReviewsService.create). The row
                          // always shows for a mentor now (2026-09-07, per
                          // request) rather than disappearing until eligible
                          // — a locked row with a lock glyph explains why
                          // instead of the feature looking simply missing;
                          // tapping it early routes to Verification instead
                          // of a form that would just 403.
                          if (isMentor)
                            Builder(
                              builder: (context) {
                                final universityId =
                                    myProfileAsync.asData?.value.universityId;
                                final canReview =
                                    isVerified && universityId != null;
                                // A review is write-once — once posted the row
                                // reads "Reviewed" and does nothing.
                                final alreadyReviewed =
                                    canReview &&
                                    (ref
                                            .watch(
                                              hasReviewedUniversityProvider(
                                                universityId,
                                              ),
                                            )
                                            .asData
                                            ?.value ??
                                        false);
                                return _MenuRow(
                                  icon: Icons.rate_review_rounded,
                                  label: alreadyReviewed
                                      ? 'Your College Review'
                                      : 'Rate Your College',
                                  locked: !canReview,
                                  subtitle: alreadyReviewed
                                      ? 'Tap to view what you submitted'
                                      : canReview
                                      ? null
                                      : !isVerified
                                      ? 'Verify your account first'
                                      : 'No college linked to your account yet',
                                  onTap: canReview
                                      ? () => openUniversityReview(
                                          context,
                                          ref,
                                          universityId: universityId,
                                          universityName:
                                              myProfileAsync
                                                  .asData
                                                  ?.value
                                                  .universityName ??
                                              'Your college',
                                          asMentorOwnCollege: true,
                                        )
                                      : !isVerified
                                      ? () =>
                                            context.go('/profile/verification')
                                      : () => showAppSnackBar(
                                          context,
                                          'No college is linked to your account — message support to get this fixed.',
                                        ),
                                );
                              },
                            ),
                          // Mentors already have Wallet as the top-level
                          // "Earnings" tab — this row is aspirant-only, since
                          // the Mentors tab took over that slot in the
                          // aspirant bottom nav.
                          if (user?.role != UserRole.mentor)
                            _MenuRow(
                              icon: Icons.account_balance_wallet_rounded,
                              label: 'Wallet',
                              onTap: () => context.go('/wallet'),
                            ),
                          // UNI-43 Refer & Earn — both roles, on the main
                          // Profile menu (not inside Settings).
                          _MenuRow(
                            icon: Icons.card_giftcard_rounded,
                            label: 'Refer and earn',
                            subtitle: isMentor
                                ? 'Earn ₹50 for every PG mentor you invite'
                                : 'Earn 5 Uniminutes for every PG mentor you invite',
                            tag: ref.watch(referralIsNewProvider)
                                ? 'NEW'
                                : null,
                            onTap: () => context.push('/profile/referrals'),
                          ),
                          _MenuRow(
                            icon: Icons.settings_rounded,
                            label: 'Settings',
                            onTap: () => context.go('/profile/settings'),
                          ),
                          // Same support chat the Sessions tab's "Need
                          // help?" banner opens (SupportChatScreen, lazily
                          // provisioned per user) — just a second entry
                          // point, not a separate support system. Available
                          // to both roles.
                          _MenuRow(
                            icon: Icons.support_agent_rounded,
                            label: 'Need Help?',
                            onTap: () => context.push('/help'),
                            isLast: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      padding: EdgeInsets.zero,
                      onTap: () =>
                          ref.read(authControllerProvider.notifier).logout(),
                      child: const Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Icon(
                              Icons.logout_rounded,
                              size: 20,
                              color: AppColors.error,
                            ),
                            SizedBox(width: AppSpacing.md),
                            Text(
                              'Log Out',
                              style: TextStyle(
                                fontSize: AppFont.md,
                                color: AppColors.error,
                                fontWeight: AppFont.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Self-service opt-in/out of appearing in GET /mentors — no admin or DB
/// script needed. Shown for MENTOR-role users regardless of verification
/// status, but a note clarifies they won't actually be discoverable until
/// verified (see MentorsService eligibility filter).
/// Shared between the Profile screen and the Mentor Dashboard — same
/// toggle, same state, wherever it's placed.
class MentorAvailabilityCard extends ConsumerStatefulWidget {
  const MentorAvailabilityCard({super.key});

  @override
  ConsumerState<MentorAvailabilityCard> createState() =>
      _MentorAvailabilityCardState();
}

class _MentorAvailabilityCardState
    extends ConsumerState<MentorAvailabilityCard> {
  bool _saving = false;

  // main.dart's app-resume hook (and the explicit invalidate() calls after
  // a review submit) only refresh myProfileProvider/hasReviewedUniversityProvider
  // on specific events — neither fires for a device that just sits on this
  // tab with the app continuously foregrounded (no real background→resume
  // cycle), which is exactly what a real report described: a mentor whose
  // review/availability had genuinely already gone through server-side kept
  // seeing this card as locked/stale regardless. A cheap periodic refresh
  // while this card is actually on screen bounds that staleness to ~20s
  // instead of "indefinitely, until something else happens to trigger it".
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!_saving) {
        ref.invalidate(myProfileProvider);
        ref.invalidate(hasReviewedUniversityProvider);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _toggle(bool value) async {
    setState(() => _saving = true);
    try {
      await ref.read(usersApiProvider).updateProfile(isMentorAvailable: value);
      ref.invalidate(myProfileProvider);
    } catch (e) {
      if (!mounted) return;
      final message = e is DioException
          ? ((e.response?.data as Map<String, dynamic>?)?['message']
                    as String? ??
                e.message ??
                '$e')
          : '$e';
      showAppSnackBar(context, message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(myProfileProvider);
    // valueOrNull (not asData?.value) so a background refresh — every
    // `ref.invalidate(myProfileProvider)` this screen fires — doesn't
    // momentarily blank the profile out and make a verified mentor's switch
    // fall through to the "not verified" branch (that bug sent a tap on the
    // toggle straight to the verification screen).
    final profile = profileAsync.hasValue ? profileAsync.value : null;
    final firstLoad = profile == null;
    final isAvailable = profile?.isMentorAvailable ?? false;
    final isVerified = profile?.verificationStatus == 'VERIFIED';

    // Mentors verified under the college-review requirement can't switch on
    // call bookings until they've posted a review of their own college
    // (mirrors UsersService.updateProfile's gate). Only relevant once
    // verified and a college is linked.
    final needsCollegeReview =
        (profile?.mustReviewCollege ?? false) && profile?.universityId != null;
    final hasReviewedCollege = needsCollegeReview
        ? (ref
                  .watch(hasReviewedUniversityProvider(profile!.universityId!))
                  .asData
                  ?.value ??
              false)
        : true;
    final reviewGateOpen =
        isVerified && needsCollegeReview && !hasReviewedCollege;

    Future<void> openReview() =>
        openUniversityReview(
          context,
          ref,
          universityId: profile!.universityId!,
          universityName: profile.universityName ?? 'Your college',
          asMentorOwnCollege: true,
        ).then((_) {
          // myProfileProvider alone isn't enough — hasReviewedUniversityProvider
          // is a separate autoDispose.family cache keyed by universityId, and
          // rebuilding this widget from a fresh profile doesn't itself refetch
          // an already-resolved family entry. Without this, "review submitted"
          // could still read back as "not reviewed" and leave the gate stuck
          // open in the very same session that just cleared it.
          ref.invalidate(myProfileProvider);
          ref.invalidate(hasReviewedUniversityProvider);
        });

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Accepting call bookings',
                  style: TextStyle(
                    fontWeight: AppFont.bold,
                    fontSize: AppFont.md,
                  ),
                ),
              ),
              if (_saving || firstLoad)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                // Real switch for a verified mentor with no open gate; a
                // plainly-disabled one when unverified. When the college-
                // review gate is open, tapping opens the review flow
                // instead of toggling — the "Verify now" / "Review your
                // college" link below is otherwise the only route, so a
                // stray tap on the control can't yank the mentor off this
                // screen.
                Switch(
                  value: isVerified && isAvailable,
                  activeThumbColor: AppColors.primary,
                  onChanged: !isVerified
                      ? null
                      : reviewGateOpen
                      ? (_) => openReview()
                      : _toggle,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            !isVerified
                ? 'Students can already find and message you. Verify your '
                      'identity to start accepting paid calls and earning too.'
                : reviewGateOpen
                ? 'Students can always message you. Add a review of your '
                      'college to unlock paid call bookings — it takes a minute '
                      'and helps future applicants.'
                : 'Students can always message you. This only controls whether '
                      'they can book a paid call — it stays on until you turn '
                      'it off yourself.',
            style: const TextStyle(
              fontSize: AppFont.xs,
              color: AppColors.textSecondary,
            ),
          ),
          if (!firstLoad && !isVerified) ...[
            const SizedBox(height: AppSpacing.xs),
            GestureDetector(
              onTap: () => context.go('/profile/verification'),
              child: const Text(
                'Verify Now',
                style: TextStyle(
                  fontSize: AppFont.xs,
                  fontWeight: AppFont.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
          ] else if (!firstLoad && reviewGateOpen) ...[
            const SizedBox(height: AppSpacing.xs),
            GestureDetector(
              onTap: openReview,
              child: const Text(
                'Review your college',
                style: TextStyle(
                  fontSize: AppFont.xs,
                  fontWeight: AppFont.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.onTap});
  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: AppFont.xl,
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
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 36, color: AppColors.border);
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isLast = false,
    this.subtitle,
    this.locked = false,
    this.tag,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isLast;

  /// A small highlighted tag before the chevron, e.g. "NEW".
  final String? tag;

  /// Shown under the label — e.g. "Verify your account first" while [locked].
  final String? subtitle;

  /// Renders the row dimmed with a lock glyph instead of the usual chevron.
  /// The row still handles [onTap] — a locked row explains why rather than
  /// disappearing, so the feature isn't invisible before it unlocks.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          border: isLast
              ? null
              : const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: locked
                    ? AppColors.textMuted.withValues(alpha: 0.12)
                    : AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 17,
                color: locked ? AppColors.textMuted : AppColors.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: AppFont.md,
                      fontWeight: AppFont.medium,
                      color: locked
                          ? AppColors.textMuted
                          : AppColors.textPrimary,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: AppFont.xs,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (tag != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tag!,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: AppFont.bold,
                    letterSpacing: 0.8,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Icon(
              locked ? Icons.lock_outline_rounded : Icons.chevron_right_rounded,
              size: locked ? 18 : 22,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/college_wishlist_api.dart';
import '../../core/network/university_reviews_api.dart'
    show hasReviewedUniversityProvider;
import '../../core/network/users_api.dart';
import '../../core/network/wishlist_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/sharing/share_impact_nudge.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../home/feed/community_feed_controller.dart'
    show FeedFilter, communityFeedProvider;
import '../home/feed/compose_fab.dart' show composeFromHome;
import '../home/feed/mentor_stories.dart'
    show hasOwnStory, openOwnStory, storyPostsProvider;
import '../home/feed/scope_post.dart' show PostType;
import '../home/mentor_home_screen.dart' show mentorDashboardStatsProvider;
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import '../sharing/impact/share_impact_screen.dart';
import '../universities/university_review_screen.dart'
    show CollegeReviewPromptBanner, openUniversityReview;
import '../wallet/wallet_screen.dart' show walletBalanceProvider;
import 'profile_page_parts.dart';

String? _verificationLabel(String? status) {
  switch (status) {
    case 'VERIFIED':
      return null;
    case 'SUBMITTED':
    case 'UNDER_REVIEW':
      return 'Pending review';
    case 'REJECTED':
      return 'Resubmit needed';
    default:
      return 'Unverified';
  }
}

Color _verificationColor(String? status) {
  switch (status) {
    case 'SUBMITTED':
    case 'UNDER_REVIEW':
      return AppColors.info;
    case 'REJECTED':
      return AppColors.error;
    default:
      return AppColors.warning;
  }
}

/// Pull down on the Profile: reload everything the page shows. One failed
/// request must not stop the others, so errors are swallowed here (each
/// card already has its own way of showing "could not load").
Future<void> _refreshProfile(WidgetRef ref, {required bool isMentor}) async {
  Future<void> quiet(Future<Object?> f) async {
    try {
      await f;
    } catch (_) {}
  }

  await Future.wait([
    quiet(ref.refresh(myProfileProvider.future)),
    quiet(ref.refresh(walletBalanceProvider.future)),
    quiet(ref.refresh(sessionsListProvider.future)),
    if (isMentor) quiet(ref.refresh(mentorDashboardStatsProvider.future)),
    quiet(ref.read(communityFeedProvider(FeedFilter.mine).notifier).refresh()),
    quiet(ref.read(communityFeedProvider(FeedFilter.saved).notifier).refresh()),
  ]);
}

class ProfileHomeScreen extends ConsumerStatefulWidget {
  const ProfileHomeScreen({super.key});

  @override
  ConsumerState<ProfileHomeScreen> createState() => _ProfileHomeScreenState();
}

class _ProfileHomeScreenState extends ConsumerState<ProfileHomeScreen> {
  int _tab = 0; // 0 = my posts, 1 = saved
  final _scroll = ScrollController();
  final _tabsKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Switch the My posts / Saved tab and bring the grid into view. A number
  /// under the photo (Sparks, Saved…) and the shortlist tiles both use this.
  void _openTab(int tab) {
    setState(() => _tab = tab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _tabsKey.currentContext;
      if (ctx == null || !mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final myProfileAsync = ref.watch(myProfileProvider);
    final displayName = (user?.displayName.isNotEmpty ?? false)
        ? user!.displayName
        : 'Student';
    final isMentor = user?.role == UserRole.mentor;
    // The official Uniscope account has no wallet, no calls and no referrals.
    final isOfficial = user?.isOfficial ?? false;
    final savedColleges = ref.watch(savedCollegeIdsProvider).value?.length ?? 0;
    final savedMentors = ref.watch(savedMentorIdsProvider).value?.length ?? 0;
    // Verification proves a mentor's college identity to aspirants booking
    // them — aspirants aren't vetted for anything, so this whole section
    // (status chip + Get Verified prompt) only applies to mentors.
    final verificationStatus = myProfileAsync.asData?.value.verificationStatus;
    final isVerified = verificationStatus == 'VERIFIED';
    final profile = myProfileAsync.asData?.value;
    // Until the profile arrives, the bio and the "Next" card would point at
    // things the person may already have done, so they wait with a grey bar.
    final profileLoading = profile == null && myProfileAsync.isLoading;
    // A story from the last 24 hours puts a ring on the photo; tapping it plays
    // the story (the camera badge still changes the photo).
    final hasStory = ref.watch(storyPostsProvider.select(hasOwnStory));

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
              label: 'Add your UPI ID',
              hint: 'You need it to withdraw your earnings.',
              done: (profile?.upiId ?? '').isNotEmpty,
              onTap: () => context.go('/profile/edit'),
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
    const green = (Color(0xFFE1F5EE), Color(0xFF085041));
    const purple = (Color(0xFFEEEDFE), Color(0xFF3C3489));
    const amber = (Color(0xFFFAEEDA), Color(0xFF633806));
    const blue = (Color(0xFFE6F1FB), Color(0xFF0C447C));
    String? nonEmpty(String? v) => (v == null || v.trim().isEmpty) ? null : v;
    final languages = (profile?.languages.isNotEmpty ?? false)
        ? profile!.languages.join(', ')
        : nonEmpty(profile?.preferredLanguage);
    final fieldLine = [
      nonEmpty(profile?.stream),
      nonEmpty(profile?.qualification),
      nonEmpty(profile?.specialization),
    ].whereType<String>().map((e) => e.trim()).join(' \u00b7 ');
    final chips = <ProfileChip>[
      if (isMentor) ...[
        if (nonEmpty(profile?.universityName) != null)
          ProfileChip(
            profile!.universityName!,
            green.$1,
            green.$2,
            Icons.school_rounded,
          ),
        // Field, degree and specialization in one chip ("Medical · MD ·
        // Paediatrics"): what an aspirant sees first when choosing a mentor.
        if (fieldLine.isNotEmpty) ProfileChip(fieldLine, purple.$1, purple.$2),
        if (languages != null)
          ProfileChip(languages, amber.$1, amber.$2, Icons.translate_rounded),
        if (nonEmpty(profile?.preferredMentorshipTiming) != null)
          ProfileChip(
            profile!.preferredMentorshipTiming!,
            blue.$1,
            blue.$2,
            Icons.schedule_rounded,
          ),
      ] else ...[
        ProfileChip('Aspirant', green.$1, green.$2),
        if (nonEmpty(profile?.stream) != null)
          ProfileChip(profile!.stream!, purple.$1, purple.$2),
        if (nonEmpty(profile?.qualification) != null)
          ProfileChip(profile!.qualification!, amber.$1, amber.$2),
        // The goal: what they are aiming for.
        if (nonEmpty(profile?.courseInterested) != null)
          ProfileChip(
            'Target: ${profile!.courseInterested!.trim()}',
            blue.$1,
            blue.$2,
            Icons.flag_outlined,
          ),
      ],
    ];
    final mine = ref.watch(communityFeedProvider(FeedFilter.mine));
    final savedPostsState = ref.watch(communityFeedProvider(FeedFilter.saved));
    final sparks = mine.posts.fold<int>(
      0,
      (a, p) => a + p.counts.values.fold<int>(0, (x, y) => x + y),
    );
    final more = mine.next != null ? '+' : '';
    final dashAsync = isMentor ? ref.watch(mentorDashboardStatsProvider) : null;
    final dash = dashAsync?.asData?.value;
    final savedAll = savedPostsState.posts.length;
    final stats = isMentor
        ? [
            ProfileStat(
              '${dash?.totalSessionsCount ?? 0}',
              'Calls',
              onTap: () => context.go('/chats'),
            ),
            dash?.rating == null
                ? const ProfileStat(
                    '',
                    'Rating',
                    emptyHint: 'Ratings appear after your first reviewed call.',
                  )
                : ProfileStat(
                    dash!.rating!.toStringAsFixed(1),
                    'Rating',
                    onTap: () => context.push('/profile/reviews'),
                  ),
            ProfileStat('$sparks$more', 'Sparks', onTap: () => _openTab(0)),
          ]
        : [
            ProfileStat(
              '${mine.posts.length}$more',
              'Posts',
              onTap: () => _openTab(0),
            ),
            ProfileStat('$sparks$more', 'Sparks', onTap: () => _openTab(0)),
            ProfileStat('$savedAll', 'Saved', onTap: () => _openTab(1)),
          ];
    final menuDot =
        ref.watch(referralIsNewProvider) ||
        (isMentor && ref.watch(shareImpactIsNewProvider));

    // Tall enough for the switch at the user's text size.
    final tabBarExtent =
        (46 + MediaQuery.textScalerOf(context).scale(13) * 1.25).ceilToDouble();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _refreshProfile(ref, isMentor: isMentor),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: ProfileHeader(
                name: displayName,
                avatarUrl: profile?.avatarUrl,
                hasStory: hasStory,
                onStoryTap: () => openOwnStory(context, ref),
                loading: profileLoading,
                isMentor: isMentor,
                isVerified: isVerified,
                statusLabel: isMentor && profile != null
                    ? _verificationLabel(verificationStatus)
                    : null,
                statusColor: _verificationColor(verificationStatus),
                onStatusTap: () => context.go('/profile/verification'),
                chips: chips.take(isMentor ? 3 : 4).toList(),
                bio: profile?.bio,
                uniqueId: profile?.uniqueId,
                menuDot: menuDot,
                onMenu: () => showProfileMenu(context, ref),
                onEditAvatar: () => context.push('/profile/avatar'),
                onEdit: () => context.go('/profile/edit'),
                onEditBio: () => showBioSheet(context, current: profile?.bio),
                stats: stats,
                onShare: () => shareProfile(
                  context,
                  ref,
                  name: displayName,
                  isMentor: isMentor,
                ),
                secondaryLabel: isOfficial
                    ? 'Settings'
                    : isMentor
                    ? 'Share your impact'
                    : 'Refer and earn',
                onSecondary: isOfficial
                    ? () => context.go('/profile/settings')
                    : isMentor
                    ? () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const ShareImpactScreen(),
                        ),
                      )
                    : () => context.push('/profile/referrals'),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NextStepCard(steps: scopeSteps, loading: profileLoading),
                    if (isMentor) ...[
                      const CollegeReviewPromptBanner(),
                      // Before verification the "Next: Get verified" line above
                      // already says it, so the call switch (locked until then)
                      // only appears once there is something to switch.
                      if (profile == null || isVerified) ...[
                        const MentorAvailabilityCard(),
                        const SizedBox(height: 12),
                      ],
                    ],
                    if (!isOfficial) ...[
                      // A mentor's earnings and Withdraw live in the Wallet
                      // tab; only a student's Uniminute balance is shown here.
                      if (!isMentor) const MoneyCard(),
                      UpcomingCallCard(isMentor: isMentor),
                    ],
                    // The mentor's reviews, once the numbers are in (a failed
                    // load simply hides the card).
                    if (isMentor &&
                        !isOfficial &&
                        (dash != null ||
                            ((dashAsync?.isLoading ?? false) &&
                                !(dashAsync?.hasError ?? false))))
                      PublicProfileCard(
                        loaded: dash != null,
                        rating: dash?.rating,
                        reviewCount: dash?.reviewCount ?? 0,
                        onReviews: () => context.push('/profile/reviews'),
                      ),
                  ],
                ),
              ),
            ),
            // The switch stays stuck to the top while the grid scrolls.
            SliverToBoxAdapter(child: SizedBox(key: _tabsKey, height: 0)),
            SliverPersistentHeader(
              pinned: true,
              delegate: ProfileTabsBarDelegate(
                extent: tabBarExtent,
                child: ProfileTabsBar(
                  tab: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                12,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              sliver: SliverToBoxAdapter(
                child: ProfileTabsBody(isMentor: isMentor, tab: _tab),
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
          // Until the profile arrives we cannot tell whether this mentor is
          // verified, so the explanation waits instead of saying "verify".
          if (!firstLoad)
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

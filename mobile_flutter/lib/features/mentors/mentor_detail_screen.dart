import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/community_api.dart';
import '../../core/network/mentors_api.dart';
import '../../core/network/reviews_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../home/feed/mentor_stories.dart'
    show hasStoryBy, openStoryOf, storyPostsProvider;
import '../home/feed/scope_post.dart';
import '../profile/profile_page_parts.dart'
    show
        PostGridPlaceholder,
        PostTile,
        ProfileChip,
        ProfileChipWrap,
        ProfileSegment,
        ProfileStat,
        ProfileStatsRow,
        ProfileTabsBarDelegate,
        StoryAvatarRing;
import '../reports/safety_menu_sheet.dart';
import '../sessions/call_request_sheet.dart';
import 'mentor_list_screen.dart' show startChatWithMentor;

final mentorDetailProvider = FutureProvider.autoDispose.family<Mentor, String>(
  (ref, mentorId) => ref.watch(mentorsApiProvider).getById(mentorId),
);

final mentorReviewsListProvider = FutureProvider.autoDispose
    .family<List<MentorReview>, String>(
      (ref, mentorId) => ref.watch(reviewsApiProvider).listForMentor(mentorId),
    );

/// A mentor's public page, laid out like the person's own Profile: photo with
/// the numbers beside it, name and bio, the Chat / Call buttons right under
/// them, then a pinned switch between their posts and their reviews. Reviews
/// are written from the post-session flow in SessionListScreen, never here.
class MentorDetailScreen extends ConsumerWidget {
  const MentorDetailScreen({super.key, required this.mentorId});
  final String mentorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mentorAsync = ref.watch(mentorDetailProvider(mentorId));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: mentorAsync.when(
        loading: () => const _HeaderScaffold(
          child: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
        error: (err, _) => _HeaderScaffold(
          child: EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Could not load this mentor',
            message: 'Check your connection and try again.',
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(mentorDetailProvider(mentorId)),
          ),
        ),
        data: (mentor) => Column(
          children: [
            _GradientHeader(
              mentorId: mentor.id,
              mentorName: mentor.displayName,
              title: mentor.uniqueId == null ? null : '@${mentor.uniqueId}',
            ),
            Expanded(child: _MentorProfileView(mentor: mentor)),
          ],
        ),
      ),
    );
  }
}

/// Header + a plain body, for the loading and error states — keeps the
/// back button reachable even when the mentor never loads.
class _HeaderScaffold extends StatelessWidget {
  const _HeaderScaffold({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _GradientHeader(),
        Expanded(child: child),
      ],
    );
  }
}

class _GradientHeader extends ConsumerWidget {
  const _GradientHeader({this.mentorId, this.mentorName, this.title});

  final String? mentorId;
  final String? mentorName;

  /// The mentor's ID once loaded ("@M11260000001"); a plain label while the
  /// page is still loading.
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      color: AppColors.background,
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
          AppSpacing.xs,
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
              ),
              tooltip: 'Back',
            ),
            Expanded(
              child: Text(
                title ?? 'MENTOR PROFILE',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: title == null ? AppFont.sm : AppFont.md,
                  fontWeight: AppFont.bold,
                  letterSpacing: title == null ? 1.4 : 0.2,
                ),
              ),
            ),
            if (mentorId != null && mentorName != null)
              IconButton(
                onPressed: () => showSafetyMenuSheet(
                  context,
                  ref,
                  userId: mentorId!,
                  userLabel: mentorName!,
                ),
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.textPrimary,
                ),
                tooltip: 'Report or block',
              )
            else
              // Balances the back button so the title stays optically
              // centred while the mentor data (and thus the menu) hasn't
              // loaded yet.
              const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}

/// The scrolling page: the header, then the pinned Posts / Reviews switch and
/// whichever of the two is selected.
class _MentorProfileView extends StatefulWidget {
  const _MentorProfileView({required this.mentor});
  final Mentor mentor;

  @override
  State<_MentorProfileView> createState() => _MentorProfileViewState();
}

class _MentorProfileViewState extends State<_MentorProfileView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final mentor = widget.mentor;
    // Tall enough for the switch at the user's text size.
    final tabBarExtent =
        (46 + MediaQuery.textScalerOf(context).scale(13) * 1.25).ceilToDouble();
    final reviewsLabel = mentor.reviewCount > 0
        ? 'Reviews · ${mentor.reviewCount}'
        : 'Reviews';

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _MentorHeader(
            mentor: mentor,
            onOpenReviews: () => setState(() => _tab = 1),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: ProfileTabsBarDelegate(
            extent: tabBarExtent,
            child: ProfileSegment(
              labels: ['Posts', reviewsLabel],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          sliver: SliverToBoxAdapter(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.passthrough,
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: _tab == 0
                  ? _MentorPosts(
                      key: const ValueKey('tab-posts'),
                      mentorId: mentor.id,
                    )
                  : _MentorReviews(
                      key: const ValueKey('tab-reviews'),
                      mentorId: mentor.id,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MentorHeader extends ConsumerWidget {
  const _MentorHeader({required this.mentor, required this.onOpenReviews});
  final Mentor mentor;
  final VoidCallback onOpenReviews;

  static const _ring = Color(0xFFBA7517);
  static const _green = (Color(0xFFE1F5EE), Color(0xFF085041));
  static const _purple = (Color(0xFFEEEDFE), Color(0xFF3C3489));
  static const _amber = (Color(0xFFFAEEDA), Color(0xFF633806));
  static const _blue = (Color(0xFFE6F1FB), Color(0xFF0C447C));
  static const _grey = (Color(0xFFEEF1EF), Color(0xFF4A5A52));

  String? _clean(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v.trim();

  /// The college with its district/state appended (many colleges share a
  /// name across districts) and the year of study.
  String? get _college {
    final uni = mentor.university;
    if (uni == null) return null;
    // Some names already end with the place ("…Medical Sciences, Delhi"); adding
    // "New Delhi, Delhi" after that would only repeat it.
    final place = uni.locationLabel;
    final repeats =
        place.isEmpty ||
        (uni.state != null &&
            uni.state!.isNotEmpty &&
            uni.name.toLowerCase().contains(uni.state!.toLowerCase()));
    final name = repeats ? uni.name : '${uni.name}, $place';
    return mentor.yearOfStudy == null
        ? name
        : '$name \u00b7 Year ${mentor.yearOfStudy}';
  }

  /// Field, degree and specialization in one chip ("Medical · MD · Paediatrics").
  String get _fieldLine => [
    _clean(mentor.stream) ?? _clean(mentor.specialty),
    _clean(mentor.qualification),
    _clean(mentor.specialization),
  ].whereType<String>().join(' \u00b7 ');

  List<ProfileChip> get _chips {
    final field = _fieldLine;
    return [
      if (_college != null)
        ProfileChip(_college!, _green.$1, _green.$2, Icons.school_rounded),
      if (field.isNotEmpty) ProfileChip(field, _purple.$1, _purple.$2),
      if (mentor.languages.isNotEmpty)
        ProfileChip(
          mentor.languages.join(', '),
          _amber.$1,
          _amber.$2,
          Icons.translate_rounded,
        ),
      // Advisory only: nothing blocks a booking on another day.
      if (mentor.availableDays.isNotEmpty)
        ProfileChip(
          'Usually free ${mentor.availableDays.join(' \u00b7 ')}',
          _blue.$1,
          _blue.$2,
          Icons.schedule_rounded,
        ),
      if (_clean(mentor.gender) != null)
        ProfileChip(
          _clean(mentor.gender)!,
          _grey.$1,
          _grey.$2,
          Icons.person_outline_rounded,
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A story from the last 24 hours puts the ring on the photo, and tapping
    // the photo plays it, like Instagram.
    final hasStory = ref.watch(
      storyPostsProvider.select((s) => hasStoryBy(s, mentor.id)),
    );
    final isAspirant =
        ref.watch(authControllerProvider).user?.role == UserRole.aspirant;
    final bio = _clean(mentor.bio);
    final chips = _chips;
    final stats = [
      ProfileStat('${mentor.studentsHelped ?? 0}', 'Students'),
      if (mentor.rating == null)
        const ProfileStat(
          '',
          'Rating',
          emptyHint:
              'No ratings yet. They appear after the first reviewed call.',
        )
      else
        ProfileStat(
          mentor.rating!.toStringAsFixed(1),
          'Rating',
          onTap: onOpenReviews,
        ),
      ProfileStat('${mentor.reviewCount}', 'Reviews', onTap: onOpenReviews),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                key: const Key('mentor-photo'),
                onTap: hasStory
                    ? () => openStoryOf(
                        context,
                        ref,
                        mentor.id,
                        callsOn: isAspirant && mentor.isAvailable,
                      )
                    : null,
                child: StoryAvatarRing(
                  name: mentor.displayName,
                  avatarUrl: mentor.avatarUrl,
                  hasStory: hasStory,
                  ring: _ring,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: ProfileStatsRow(stats: stats)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Flexible(
                child: Text(
                  mentor.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (mentor.isVerified) ...[
                const SizedBox(width: 6),
                const Tooltip(
                  message: 'Verified student',
                  child: Icon(
                    Icons.verified_rounded,
                    size: 20,
                    color: AppColors.verified,
                  ),
                ),
              ],
            ],
          ),
          if (bio != null) ...[
            const SizedBox(height: 8),
            Text(
              bio,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 10),
            ProfileChipWrap(chips: chips),
          ],
          _ActionArea(mentor: mentor),
        ],
      ),
    );
  }
}

/// Call status and the Chat / Call buttons. Chat and call are aspirant→mentor
/// actions. A mentor viewing ANOTHER mentor gets Chat only (UNI-35) — the real
/// call flow would run a Uniminutes balance check against a wallet that never
/// funds calls — and sees no call status at all. Anyone else (an admin, or a
/// mentor on their own page) sees the status but has nothing to tap.
class _ActionArea extends ConsumerWidget {
  const _ActionArea({required this.mentor});
  final Mentor mentor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewer = ref.watch(authControllerProvider).user;
    final isAspirant = viewer?.role == UserRole.aspirant;
    final isPeerMentor =
        viewer?.role == UserRole.mentor && viewer?.id != mentor.id;
    // The official Uniscope account never calls or chats (the server refuses it).
    final canAct =
        (isAspirant || isPeerMentor) && !(viewer?.isOfficial ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Says what the Call button below will do: calls are stated intent,
        // never "online" (chat is always open).
        if (!isPeerMentor) ...[
          const SizedBox(height: 12),
          CallAvailabilityChip(isAvailable: mentor.isAvailable),
        ],
        if (canAct) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => startChatWithMentor(context, ref, mentor.id),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.primaryDark),
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.forum_rounded, size: 18),
                  label: const Text(
                    'Chat',
                    style: TextStyle(fontWeight: AppFont.bold),
                  ),
                ),
              ),
              if (!isPeerMentor) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: mentor.isAvailable
                        ? () => showCallRequestSheet(
                            context,
                            ref,
                            mentorId: mentor.id,
                            mentorName: mentor.displayName,
                            mentorWindows: mentor.availableDays,
                          )
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      minimumSize: const Size.fromHeight(42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.call_rounded, size: 18),
                    label: Text(
                      mentor.isAvailable ? 'Call' : 'Calls off',
                      style: const TextStyle(fontWeight: AppFont.bold),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// The mentor's latest posts, so an aspirant can read how they think before
/// booking.
final _mentorPostsProvider = FutureProvider.autoDispose
    .family<List<ScopePost>, String>((ref, mentorId) async {
      final page = await ref
          .watch(communityApiProvider)
          .list(authorId: mentorId, limit: 24);
      return page.posts;
    });

class _MentorPosts extends ConsumerWidget {
  const _MentorPosts({super.key, required this.mentorId});
  final String mentorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(_mentorPostsProvider(mentorId))
        .when(
          loading: () => const PostGridPlaceholder(),
          error: (_, _) => const EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Could not load posts',
            message: 'Check your connection and try again.',
          ),
          data: (posts) => posts.isEmpty
              ? const EmptyState(
                  icon: Icons.edit_note_rounded,
                  title: 'No posts yet',
                  message: 'Their tips and answers will show up here.',
                )
              : GridView.builder(
                  key: const ValueKey('mentor-posts'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: posts.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.9,
                  ),
                  itemBuilder: (_, i) => PostTile(post: posts[i]),
                ),
        );
  }
}

class _MentorReviews extends ConsumerWidget {
  const _MentorReviews({super.key, required this.mentorId});
  final String mentorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(mentorReviewsListProvider(mentorId));
    return reviewsAsync.when(
      loading: () => const Column(children: [SkeletonCard(), SkeletonCard()]),
      error: (err, _) => const EmptyState(
        icon: Icons.wifi_off_rounded,
        title: 'Could not load reviews',
        message: 'Check your connection and try again.',
      ),
      data: (reviews) => reviews.isEmpty
          ? const EmptyState(
              icon: Icons.star_rounded,
              title: 'No reviews yet',
              message:
                  'Reviews appear here after aspirants complete a session.',
            )
          : Column(
              children: [
                for (final review in reviews) _ReviewTile(review: review),
              ],
            ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});
  final MentorReview review;

  /// Coarse relative age — reviews are anonymous, so the date is the only
  /// context a reader gets about how current the feedback is.
  String get _age {
    final created = DateTime.tryParse(review.createdAt);
    if (created == null) return '';
    final days = DateTime.now().difference(created).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return '$days days ago';
    if (days < 30) {
      final weeks = (days / 7).floor();
      return weeks == 1 ? '1 week ago' : '$weeks weeks ago';
    }
    final months = (days / 30).floor();
    return months <= 1 ? '1 month ago' : '$months months ago';
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Reviewers stay anonymous by product design — no name, no
              // avatar initials that could identify them.
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Text(
                'Anonymous',
                style: TextStyle(
                  fontSize: AppFont.sm,
                  fontWeight: AppFont.semibold,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              for (var i = 0; i < 5; i++)
                Icon(
                  i < review.rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  size: 14,
                  color: AppColors.warning,
                ),
            ],
          ),
          if (review.comment != null && review.comment!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              review.comment!,
              style: const TextStyle(
                fontSize: AppFont.sm,
                color: AppColors.textPrimary,
                height: 1.45,
              ),
            ),
          ],
          if (_age.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _age,
              style: const TextStyle(
                fontSize: AppFont.xs,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

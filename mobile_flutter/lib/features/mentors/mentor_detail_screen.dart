import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/community_api.dart';
import '../../core/network/mentors_api.dart';
import '../../core/network/reviews_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../home/feed/scope_post.dart';
import '../profile/profile_page_parts.dart' show PostTile;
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

/// Read-only mentor profile: identity, track record, bio, expertise, and
/// reviews, over a persistent Chat / Call action bar. Reviews are written
/// from the post-session flow in SessionListScreen, never from here.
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
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                child: Column(
                  // stretch, not start — otherwise cards whose content is
                  // narrow (the expertise Wrap) shrink-wrap instead of
                  // spanning the column.
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Previously floated up over the header via
                    // Transform.translate — that's a paint-only shift that
                    // doesn't reserve layout space, so it clipped the
                    // mentor's name under the header on shorter viewports.
                    const SizedBox(height: AppSpacing.md),
                    _IdentityCard(mentor: mentor),
                    _AboutCard(mentor: mentor),
                    _PostsSection(mentorId: mentorId),
                    const SizedBox(height: AppSpacing.md),
                    _ReviewsSection(
                      mentorId: mentorId,
                      reviewCount: mentor.reviewCount,
                    ),
                  ],
                ),
              ),
            ),
            _ActionBar(mentor: mentor),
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
  const _GradientHeader({this.mentorId, this.mentorName});

  final String? mentorId;
  final String? mentorName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      color: AppColors.background,
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.lg,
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
            const Expanded(
              child: Text(
                'MENTOR PROFILE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: AppFont.sm,
                  fontWeight: AppFont.bold,
                  letterSpacing: 1.4,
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

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.mentor});
  final Mentor mentor;

  /// College name with its district/state appended (2026-09-19, per client
  /// request) — many colleges share a name across different districts
  /// (generic-named DNB/Diploma hospital-training sites especially), and
  /// this profile is often reached directly rather than by drilling in
  /// from that specific college's own page, so the name alone can't tell
  /// a student which same-named college the mentor is actually from.
  String? get _affiliation {
    final uni = mentor.university;
    final collegeLine = uni == null
        ? null
        : uni.locationLabel.isEmpty
        ? uni.name
        : '${uni.name}, ${uni.locationLabel}';
    final parts = <String>[
      if (collegeLine != null) collegeLine,
      if (mentor.yearOfStudy != null) 'Year ${mentor.yearOfStudy}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The mentor's academic identity — field of study, degree, and
  /// specialisation — shown right under the college line. These used to be
  /// mixed into the "Can help with" chips alongside languages; they belong
  /// with the name/affiliation, not the "topics" list.
  List<(IconData, String)> get _academicTags {
    final field = mentor.stream?.trim().isNotEmpty == true
        ? mentor.stream!.trim()
        : (mentor.specialty?.trim().isNotEmpty == true
              ? mentor.specialty!.trim()
              : null);
    return [
      if (mentor.gender?.trim().isNotEmpty == true)
        (Icons.wc_rounded, mentor.gender!.trim()),
      if (field != null) (Icons.school_rounded, field),
      if (mentor.qualification?.trim().isNotEmpty == true)
        (Icons.school_rounded, mentor.qualification!.trim()),
      if (mentor.specialization?.trim().isNotEmpty == true)
        (Icons.workspace_premium_rounded, mentor.specialization!.trim()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppAvatar(
                name: mentor.displayName,
                size: 76,
                avatarUrl: mentor.avatarUrl,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mentor.displayName,
                      style: const TextStyle(
                        fontSize: AppFont.xl,
                        fontWeight: AppFont.extraBold,
                        color: AppColors.textPrimary,
                        height: 1.15,
                      ),
                    ),
                    if (mentor.uniqueId != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '@${mentor.uniqueId}',
                        style: const TextStyle(
                          fontSize: AppFont.xs,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (mentor.isVerified) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Verified student',
                              style: TextStyle(
                                fontSize: AppFont.xs,
                                fontWeight: AppFont.bold,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      // Calls are aspirant -> mentor only. Another mentor
                      // viewing this profile can only chat (UNI-35), so they
                      // see no call status at all; a mentor on their own
                      // profile still sees their real call status.
                      child: Consumer(
                        builder: (context, ref, _) {
                          final viewer = ref.watch(authControllerProvider).user;
                          final isPeerMentor =
                              viewer?.role == UserRole.mentor &&
                              viewer?.id != mentor.id;
                          if (isPeerMentor) return const SizedBox.shrink();
                          return CallAvailabilityChip(
                            isAvailable: mentor.isAvailable,
                          );
                        },
                      ),
                    ),
                    if (_affiliation != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _affiliation!,
                        style: const TextStyle(
                          fontSize: AppFont.sm,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (_academicTags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (icon, label) in _academicTags)
                            _ExpertiseChip(icon: icon, label: label),
                        ],
                      ),
                    ],
                    if (mentor.rating != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 18,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            mentor.rating!.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: AppFont.md,
                              fontWeight: AppFont.extraBold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '(${mentor.reviewCount} reviews)',
                            style: const TextStyle(
                              fontSize: AppFont.xs,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.mentor});
  final Mentor mentor;

  @override
  Widget build(BuildContext context) {
    final hasBio = mentor.bio != null && mentor.bio!.trim().isNotEmpty;
    // Field of study / degree / specialisation moved up to _IdentityCard
    // (right under the college line) — this section is now just the
    // languages the mentor speaks.
    final hasLanguages = mentor.languages.isNotEmpty;
    final hasDays = mentor.availableDays.isNotEmpty;

    if (!hasBio && !hasLanguages && !hasDays) return const SizedBox.shrink();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasBio) ...[
            const Text(
              'About',
              style: TextStyle(
                fontSize: AppFont.md,
                fontWeight: AppFont.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              mentor.bio!,
              style: const TextStyle(
                fontSize: AppFont.sm,
                color: AppColors.textPrimary,
                height: 1.5,
              ),
            ),
          ],
          if (hasDays) ...[
            if (hasBio) const SizedBox(height: AppSpacing.md),
            const Text(
              'Usually free on',
              style: TextStyle(
                fontSize: AppFont.md,
                fontWeight: AppFont.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            // Advisory only — the mentor said these are their typical days,
            // and nothing blocks a booking on any other day. Worded as a
            // habit ("usually") rather than a schedule so it can't be read
            // as a guarantee.
            Text(
              mentor.availableDays.join(' · '),
              style: const TextStyle(
                fontSize: AppFont.sm,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (hasLanguages) ...[
            if (hasBio || hasDays) const SizedBox(height: AppSpacing.md),
            const Text(
              'Speaks',
              style: TextStyle(
                fontSize: AppFont.md,
                fontWeight: AppFont.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final language in mentor.languages)
                  _ExpertiseChip(
                    icon: Icons.translate_rounded,
                    label: language,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpertiseChip extends StatelessWidget {
  const _ExpertiseChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: AppFont.xs,
              fontWeight: AppFont.semibold,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      ),
    );
  }
}

/// The mentor's latest posts, so an aspirant can read how they think before
/// booking. Shows nothing at all when the mentor has not posted, rather than
/// an empty box.
final _mentorPostsProvider = FutureProvider.autoDispose
    .family<List<ScopePost>, String>((ref, mentorId) async {
      final page = await ref
          .watch(communityApiProvider)
          .list(authorId: mentorId, limit: 6);
      return page.posts;
    });

class _PostsSection extends ConsumerWidget {
  const _PostsSection({required this.mentorId});
  final String mentorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = ref.watch(_mentorPostsProvider(mentorId)).asData?.value;
    if (posts == null || posts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Posts',
            style: TextStyle(
              fontSize: AppFont.lg,
              fontWeight: AppFont.extraBold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          GridView.builder(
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
        ],
      ),
    );
  }
}

class _ReviewsSection extends ConsumerWidget {
  const _ReviewsSection({required this.mentorId, required this.reviewCount});
  final String mentorId;
  final int reviewCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(mentorReviewsListProvider(mentorId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          reviewCount > 0 ? 'Reviews ($reviewCount)' : 'Reviews',
          style: const TextStyle(
            fontSize: AppFont.lg,
            fontWeight: AppFont.extraBold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        reviewsAsync.when(
          loading: () =>
              const Column(children: [SkeletonCard(), SkeletonCard()]),
          error: (err, _) => const EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Could not load reviews',
            message: 'Pull to refresh to try again.',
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
        ),
      ],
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

class _ActionBar extends ConsumerWidget {
  const _ActionBar({required this.mentor});
  final Mentor mentor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Chat and call are aspirant→mentor actions. A mentor viewing ANOTHER
    // mentor gets Chat only — there is no Call option at all (the real call
    // flow would run a Uniminutes balance check against a wallet that never
    // funds calls). Anyone else (an admin, or a mentor on their own profile)
    // has nothing to do down here: hide the whole bar.
    final viewer = ref.watch(authControllerProvider).user;
    final isAspirant = viewer?.role == UserRole.aspirant;
    final isPeerMentor =
        viewer?.role == UserRole.mentor && viewer?.id != mentor.id;
    if (!isAspirant && !isPeerMentor) return const SizedBox.shrink();
    // The official Uniscope account never calls or chats (the server refuses it).
    if (viewer?.isOfficial ?? false) return const SizedBox.shrink();

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          startChatWithMentor(context, ref, mentor.id),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),
                      icon: const Icon(Icons.forum_rounded, size: 18),
                      label: const Text(
                        'Chat',
                        style: TextStyle(fontWeight: AppFont.bold),
                      ),
                    ),
                  ),
                  // No Call option when a mentor views another mentor.
                  if (!isPeerMentor) ...[
                    const SizedBox(width: AppSpacing.sm),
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
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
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
              // Explains the disabled Call button at the exact moment it's
              // confusing, and makes the model explicit: chat never depends
              // on availability, calls do.
              if (!isPeerMentor && !mentor.isAvailable) ...[
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  "This mentor isn't taking call bookings right now. "
                  'You can still message them anytime.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/college_wishlist_api.dart';
import '../../core/network/referrals_api.dart';
import '../../core/network/sessions_api.dart';
import '../../core/network/users_api.dart';
import '../../core/network/wishlist_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/sharing/share_impact_nudge.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../common/legal_links.dart';
import '../home/feed/community_feed_controller.dart';
import '../home/feed/compose_fab.dart' show composeFromHome;
import '../home/feed/scope_post.dart';
import '../home/feed/scope_post_card.dart' show PostTypeLook;
import '../mentors/mentor_list_screen.dart' show MentorCard;
import '../sessions/call_time_windows.dart' show friendlyCallTime;
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import '../sharing/impact/share_impact_screen.dart';
import '../universities/university_list_screen.dart' show UniversityCard;
import '../universities/university_review_screen.dart'
    show openUniversityReview;
import '../../core/network/university_reviews_api.dart'
    show hasReviewedUniversityProvider;
import '../wallet/wallet_screen.dart' show walletBalanceProvider;

/// One thing that would make the profile stronger. The Profile page shows the
/// first undone one as the "next step" line.
class ScopeStep {
  const ScopeStep({
    required this.label,
    required this.hint,
    required this.done,
    this.onTap,
  });
  final String label;
  final String hint;
  final bool done;
  final VoidCallback? onTap;
}

/// A small rounded tag under the name (college, stream, languages…).
class ProfileChip {
  const ProfileChip(this.label, this.bg, this.fg, [this.icon]);
  final String label;
  final Color bg;
  final Color fg;
  final IconData? icon;
}

/// One number under the avatar (Posts, Sparks, Saved…).
class ProfileStat {
  const ProfileStat(this.value, this.label);
  final String value;
  final String label;
}

/// The top of the Profile page: a plain title bar with the menu button, the
/// avatar, the name, bio, chips and the two main buttons.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.isMentor,
    required this.isVerified,
    required this.chips,
    required this.bio,
    required this.uniqueId,
    required this.menuDot,
    required this.onMenu,
    required this.onEditAvatar,
    required this.onEdit,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.stats,
    required this.onShare,
    this.hasStory = false,
  });

  /// True while the person has a story from the last 24 hours: the photo then
  /// gets the story ring and tapping it plays the story.
  final bool hasStory;

  final String name;
  final String? avatarUrl;
  final bool isMentor;
  final bool isVerified;
  final List<ProfileChip> chips;
  final String? bio;
  final String? uniqueId;
  final bool menuDot;
  final VoidCallback onMenu;
  final VoidCallback onEditAvatar;
  final VoidCallback onEdit;
  final String secondaryLabel;
  final VoidCallback onSecondary;
  final List<ProfileStat> stats;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final ring = isMentor ? const Color(0xFFBA7517) : AppColors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Plain top bar, no coloured cover: title on the left, menu on the right.
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + 6, 6, 0),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Profile',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Stack(
                children: [
                  IconButton(
                    tooltip: 'Menu',
                    onPressed: onMenu,
                    icon: const Icon(
                      Icons.menu_rounded,
                      color: AppColors.textPrimary,
                      size: 28,
                    ),
                  ),
                  if (menuDot)
                    Positioned(
                      top: 9,
                      right: 9,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.background,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Row(
            children: [
              GestureDetector(
                onTap: onEditAvatar,
                child: hasStory
                    // A live story: the same teal-to-amber ring as on Home.
                    ? Container(
                        width: 88,
                        height: 88,
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: [
                              Color(0xFF4C9E97),
                              Color(0xFFE2A93B),
                              Color(0xFFD85A30),
                              Color(0xFF4C9E97),
                            ],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: AppAvatar(
                            name: name,
                            size: 74,
                            solid: true,
                            avatarUrl: avatarUrl,
                          ),
                        ),
                      )
                    : Container(
                        width: 88,
                        height: 88,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(color: ring, width: 3),
                        ),
                        child: AppAvatar(
                          name: name,
                          size: 76,
                          solid: true,
                          avatarUrl: avatarUrl,
                        ),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Row(
                  children: [
                    for (final st in stats)
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              st.value,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              st.label,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (isMentor && isVerified) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.verified_rounded,
                      size: 20,
                      color: AppColors.verified,
                    ),
                  ],
                ],
              ),
              // The bio sits straight under the name, like Instagram.
              const SizedBox(height: 8),
              if (bio != null && bio!.trim().isNotEmpty)
                Text(
                  bio!.trim(),
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.4,
                    color: AppColors.textPrimary,
                  ),
                )
              else
                GestureDetector(
                  onTap: onEdit,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: AppColors.primaryDark,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Add a bio',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in chips)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.bg,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (c.icon != null) ...[
                              Icon(c.icon, size: 14, color: c.fg),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              c.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: c.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              if (uniqueId != null && uniqueId!.isNotEmpty) ...[
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: uniqueId!));
                    showAppSnackBar(context, 'ID copied');
                  },
                  child: Text(
                    'ID $uniqueId  ·  tap to copy',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: onEdit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryDark,
                        minimumSize: const Size.fromHeight(42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Edit profile'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onSecondary,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        side: const BorderSide(color: AppColors.primaryDark),
                        minimumSize: const Size.fromHeight(42),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(secondaryLabel, maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Tooltip(
                    message: 'Share profile',
                    child: OutlinedButton(
                      onPressed: onShare,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        side: const BorderSide(color: AppColors.primaryDark),
                        minimumSize: const Size(46, 42),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Icon(Icons.ios_share_rounded, size: 20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }
}

/// One quiet line: the single most useful thing left to do on this profile.
class NextStepCard extends StatelessWidget {
  const NextStepCard({super.key, required this.steps});
  final List<ScopeStep> steps;

  @override
  Widget build(BuildContext context) {
    final pending = steps.where((s) => !s.done).toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    final step = pending.first;
    final doneCount = steps.length - pending.length;
    return _Gap(
      child: InkWell(
        onTap: step.onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.flag_rounded,
                size: 18,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Next: ${step.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              Text(
                '$doneCount/${steps.length}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              if (step.onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.primaryDark,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Space under a card, only while the card itself is showing.
class _Gap extends StatelessWidget {
  const _Gap({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: child);
}

/// Mentor: what can be withdrawn. Student: Uniminutes left, with a shortcut
/// to add more.
class MoneyCard extends ConsumerWidget {
  const MoneyCard({super.key, required this.isMentor});
  final bool isMentor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(walletBalanceProvider).asData?.value;
    if (wallet == null) return const SizedBox.shrink();
    final String big;
    final String small;
    final String label;
    final String action;
    if (isMentor) {
      big = '₹${wallet.balanceRupees.toStringAsFixed(0)}';
      small = '';
      label = 'Available to withdraw';
      action = 'Withdraw';
    } else {
      final left = wallet.availableUniminutes;
      big = '$left';
      final calls = left ~/ kCallSlotMinutes.first;
      small = calls > 0 ? 'about $calls ${calls == 1 ? 'call' : 'calls'}' : '';
      label = 'Uniminutes left';
      action = 'Add';
    }
    return _Gap(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        big,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (small.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          small,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: () => context.go(isMentor ? '/dashboard' : '/wallet'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                foregroundColor: AppColors.primaryDark,
                elevation: 0,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
  }
}

/// The next booked call, if there is one.
class UpcomingCallCard extends ConsumerWidget {
  const UpcomingCallCard({super.key, required this.isMentor});
  final bool isMentor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(sessionsListProvider).asData?.value ?? const [];
    final now = DateTime.now().subtract(const Duration(minutes: 30));
    final upcoming = [
      for (final s in sessions)
        if (s.confirmedFor != null &&
            s.confirmedFor!.isAfter(now) &&
            (s.status == SessionStatus.accepted ||
                s.status == SessionStatus.ringing ||
                s.status == SessionStatus.inProgress))
          s,
    ]..sort((a, b) => a.confirmedFor!.compareTo(b.confirmedFor!));
    if (upcoming.isEmpty) return const SizedBox.shrink();
    final s = upcoming.first;
    final who = isMentor ? s.aspirantName : s.mentorName;
    return _Gap(
      child: AppCard(
        onTap: () => context.go('/chats'),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFE6F1FB),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.event_rounded,
                size: 20,
                color: Color(0xFF185FA5),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Next call · ${friendlyCallTime(s.confirmedFor!)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'with $who'
                    '${s.callSlotMinutes != null ? ' · ${s.callSlotMinutes} min' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// "My posts" and "Saved" (posts, mentors, colleges) in one place.
class ProfileTabs extends ConsumerStatefulWidget {
  const ProfileTabs({super.key, required this.isMentor});
  final bool isMentor;

  @override
  ConsumerState<ProfileTabs> createState() => _ProfileTabsState();
}

class _ProfileTabsState extends ConsumerState<ProfileTabs> {
  int _tab = 0; // 0 = my posts, 1 = saved
  int _sub = 0; // saved: 0 posts, 1 mentors, 2 colleges

  @override
  Widget build(BuildContext context) {
    final myCount = ref
        .watch(communityFeedProvider(FeedFilter.mine))
        .posts
        .length;
    final savedMentors = ref.watch(savedMentorIdsProvider).value?.length ?? 0;
    final savedColleges = ref.watch(savedCollegeIdsProvider).value?.length ?? 0;
    final savedPosts = ref
        .watch(communityFeedProvider(FeedFilter.saved))
        .posts
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Segment(
          labels: ['My posts · $myCount', 'Saved'],
          index: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 12),
        if (_tab == 0)
          _PostGrid(filter: FeedFilter.mine, isMentor: widget.isMentor)
        else ...[
          if (!widget.isMentor) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final (i, label) in [
                  'Posts · $savedPosts',
                  'Mentors · $savedMentors',
                  'Colleges · $savedColleges',
                ].indexed)
                  ChoiceChip(
                    label: Text(label),
                    selected: _sub == i,
                    onSelected: (_) => setState(() => _sub = i),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (widget.isMentor || _sub == 0)
            _PostGrid(filter: FeedFilter.saved, isMentor: widget.isMentor)
          else if (_sub == 1)
            const _SavedMentors()
          else
            const _SavedColleges(),
        ],
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.labels,
    required this.index,
    required this.onChanged,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE3ECEA),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: i == index
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: i == index
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

int _sparksOf(ScopePost p) => p.counts.values.fold<int>(0, (a, b) => a + b);

class _PostGrid extends ConsumerWidget {
  const _PostGrid({required this.filter, required this.isMentor});
  final FeedFilter filter;
  final bool isMentor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(communityFeedProvider(filter));
    var posts = state.posts;
    // On my own posts the most-loved one comes first, marked Top.
    final topIds = <String>{};
    if (filter == FeedFilter.mine && posts.length > 3) {
      final ranked = [...posts]
        ..sort((a, b) => _sparksOf(b).compareTo(_sparksOf(a)));
      for (final p in ranked.take(1)) {
        if (_sparksOf(p) > 0) topIds.add(p.id);
      }
      posts = [
        ...ranked.where((p) => topIds.contains(p.id)),
        ...posts.where((p) => !topIds.contains(p.id)),
      ];
    }
    if (state.loading && posts.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (posts.isEmpty) {
      final mine = filter == FeedFilter.mine;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          children: [
            Icon(
              mine ? Icons.edit_note_rounded : Icons.bookmark_border_rounded,
              size: 44,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 8),
            Text(
              mine ? 'No posts yet' : 'No saved posts yet',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              mine
                  ? 'Share a tip, ask a question or tell what you learned.'
                  : 'Tap the bookmark on a post to keep it here.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            if (mine) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => composeFromHome(context, ref),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                ),
                child: const Text('Share your first post'),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: posts.length,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 200,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.9,
          ),
          itemBuilder: (_, i) =>
              _PostTile(post: posts[i], top: topIds.contains(posts[i].id)),
        ),
        if (state.next != null) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: state.loadingMore
                ? null
                : ref.read(communityFeedProvider(filter).notifier).loadMore,
            child: Text(state.loadingMore ? 'Loading…' : 'Show more'),
          ),
        ],
      ],
    );
  }
}

class _PostTile extends StatelessWidget {
  const _PostTile({required this.post, this.top = false});
  final ScopePost post;
  final bool top;

  @override
  Widget build(BuildContext context) {
    final t = post.scopeTheme;
    final sparks = _sparksOf(post);
    // The gold ink on the teal Ask tile is hard to read, so it goes white.
    final ink = post.type == PostType.ask ? Colors.white : t.ink;
    // Short posts get big words, long ones smaller, so a tile never looks empty.
    final len = post.text.trim().length;
    final size = len <= 40 ? 16.0 : (len <= 90 ? 13.5 : 12.0);
    return GestureDetector(
      onTap: () => context.push('/community/post/${post.id}'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: t.colors,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      post.type.icon,
                      size: 14,
                      color: post.type.accent,
                    ),
                  ),
                  const Spacer(),
                  if (top)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 12,
                            color: Color(0xFFBA7517),
                          ),
                          SizedBox(width: 2),
                          Text(
                            'Top',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF633806),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  post.text,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: size,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 11,
                    color: ink.withValues(alpha: 0.85),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$sparks',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: ink.withValues(alpha: 0.85),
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

class _SavedMentors extends ConsumerWidget {
  const _SavedMentors();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedMentorsListProvider);
    final ids = ref.watch(savedMentorIdsProvider).value;
    return saved.when(
      loading: () => const SkeletonCard(),
      error: (_, __) => const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Could not load saved mentors.'),
      ),
      data: (fetched) {
        final mentors = ids == null
            ? fetched
            : fetched.where((m) => ids.contains(m.id)).toList();
        if (mentors.isEmpty) {
          return const _EmptyLine('Tap the heart on a mentor to save them.');
        }
        return Column(
          children: [for (final m in mentors) MentorCard(mentor: m)],
        );
      },
    );
  }
}

class _SavedColleges extends ConsumerWidget {
  const _SavedColleges();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedCollegesListProvider);
    final ids = ref.watch(savedCollegeIdsProvider).value;
    return saved.when(
      loading: () => const SkeletonCard(),
      error: (_, __) => const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Could not load saved colleges.'),
      ),
      data: (fetched) {
        final colleges = ids == null
            ? fetched
            : fetched.where((u) => ids.contains(u.id)).toList();
        if (colleges.isEmpty) {
          return const _EmptyLine('Tap the heart on a college to save it.');
        }
        return Column(
          children: [
            for (final u in colleges)
              UniversityCard(
                university: u,
                onTap: () => context.push(
                  '/colleges/detail',
                  extra: {'universitySlug': u.slug, 'universityName': u.name},
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Center(
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
      ),
    ),
  );
}

/// Everything that used to be a row on the Profile page, now behind the menu.
Future<void> showProfileMenu(BuildContext parent, WidgetRef ref) {
  return Navigator.of(
    parent,
    rootNavigator: true,
  ).push<void>(MaterialPageRoute(builder: (_) => _ProfileMenu(parent: parent)));
}

class _ProfileMenu extends ConsumerWidget {
  const _ProfileMenu({required this.parent});
  final BuildContext parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final isMentor = user?.role == UserRole.mentor;
    final profile = ref.watch(myProfileProvider).asData?.value;
    final isVerified = profile?.verificationStatus == 'VERIFIED';
    final universityId = profile?.universityId;
    final canReview = isVerified && universityId != null;
    final alreadyReviewed =
        canReview &&
        (ref.watch(hasReviewedUniversityProvider(universityId)).asData?.value ??
            false);
    final referNew = ref.watch(referralIsNewProvider);
    final impactNew = ref.watch(shareImpactIsNewProvider);
    final referrals = ref.watch(referralsProvider).asData?.value;
    final referralLine = (referrals != null && referrals.invitedCount > 0)
        ? '${referrals.invitedCount} invited \u00b7 ${referrals.rewardedCount} rewarded'
        : null;

    void go(VoidCallback action) {
      Navigator.of(context).pop();
      action();
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Menu')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (isMentor) ...[
              const _Group('You'),
              _MenuCard([
                _SheetRow(
                  icon: Icons.verified_user_rounded,
                  label: 'Verification',
                  onTap: () => go(() => parent.go('/profile/verification')),
                ),
                _SheetRow(
                  icon: Icons.star_rounded,
                  label: 'Your reviews',
                  onTap: () => go(() => parent.push('/profile/reviews')),
                ),
                _SheetRow(
                  icon: Icons.rate_review_rounded,
                  label: alreadyReviewed
                      ? 'Your college review'
                      : 'Rate your college',
                  locked: !canReview,
                  onTap: () => go(() {
                    if (canReview) {
                      openUniversityReview(
                        parent,
                        ref,
                        universityId: universityId,
                        universityName:
                            profile?.universityName ?? 'Your college',
                        asMentorOwnCollege: true,
                      );
                    } else if (!isVerified) {
                      parent.go('/profile/verification');
                    } else {
                      showAppSnackBar(
                        parent,
                        'No college is linked to your account. Message support.',
                      );
                    }
                  }),
                ),
              ]),
            ],
            const _Group('Account'),
            _MenuCard([
              if (isMentor)
                _SheetRow(
                  icon: Icons.ios_share_rounded,
                  label: 'Share your impact',
                  isNew: impactNew,
                  onTap: () => go(
                    () => Navigator.of(parent).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const ShareImpactScreen(),
                      ),
                    ),
                  ),
                ),
              if (!(user?.isOfficial ?? false))
                _SheetRow(
                  icon: Icons.card_giftcard_rounded,
                  label: 'Refer and earn',
                  subtitle: referralLine,
                  isNew: referNew,
                  onTap: () => go(() => parent.push('/profile/referrals')),
                ),
              _SheetRow(
                icon: Icons.block_outlined,
                label: 'Blocked users',
                onTap: () => go(() => parent.push('/profile/blocked-users')),
              ),
              _SheetRow(
                icon: Icons.manage_accounts_rounded,
                label: 'Account & delete account',
                onTap: () => go(() => parent.go('/profile/settings')),
              ),
            ]),
            const _Group('More'),
            _MenuCard([
              _SheetRow(
                icon: Icons.support_agent_rounded,
                label: 'Need help?',
                tint: _sand,
                onTap: () => go(() => parent.push('/help')),
              ),
              _LegalRow(
                onOpen: (page) => go(() => openLegalPage(parent, page)),
              ),
            ]),
            const SizedBox(height: 32),
            _MenuCard([
              _SheetRow(
                icon: Icons.logout_rounded,
                label: 'Log out',
                danger: true,
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Log out?'),
                      content: const Text(
                        'You will need your phone number and a new OTP to sign in again.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Stay'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.error,
                          ),
                          child: const Text('Log out'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) {
                    go(
                      () => ref.read(authControllerProvider.notifier).logout(),
                    );
                  }
                },
              ),
            ]),
            const SizedBox(height: 28),
            const _MenuFooter(),
          ],
        ),
      ),
    );
  }
}

const _slate = Color(0xFF5B7083);
const _sand = Color(0xFFBA7517);

/// "Legal & policies": one row that opens the four documents underneath.
class _LegalRow extends StatefulWidget {
  const _LegalRow({required this.onOpen});
  final void Function(LegalPage page) onOpen;

  @override
  State<_LegalRow> createState() => _LegalRowState();
}

class _LegalRowState extends State<_LegalRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    const docs = <(String, LegalPage)>[
      ('Terms & Conditions', LegalPage.terms),
      ('Privacy Policy', LegalPage.privacy),
      ('Community Guidelines', LegalPage.communityGuidelines),
      ('Refund & Cancellation Policy', LegalPage.refund),
    ];
    return Column(
      children: [
        _SheetRow(
          icon: Icons.gavel_rounded,
          label: 'Legal & policies',
          tint: _slate,
          expanded: _open,
          onTap: () => setState(() => _open = !_open),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _open
              ? Column(
                  children: [
                    for (final d in docs)
                      InkWell(
                        onTap: () => widget.onOpen(d.$2),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(64, 12, 14, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  d.$1,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: AppColors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _MenuFooter extends StatelessWidget {
  const _MenuFooter();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Image.asset('assets/logo/uniscope_icon.png', height: 30),
        const SizedBox(height: 8),
        const Text(
          'Made by students, for students',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}

/// One white rounded block holding a group of rows, split by hairlines.
class _MenuCard extends StatelessWidget {
  const _MenuCard(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i < rows.length - 1)
              const Divider(height: 1, indent: 64, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 22, 0, 8),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isNew = false,
    this.danger = false,
    this.locked = false,
    this.subtitle,
    this.tint,
    this.expanded,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isNew;
  final bool danger;
  final bool locked;
  final String? subtitle;
  final Color? tint;

  /// Set only on a row that opens a list under it (shows an up/down arrow).
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.error
        : locked
        ? AppColors.textMuted
        : AppColors.textPrimary;
    final tint = danger ? AppColors.error : (this.tint ?? AppColors.primary);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: tint),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (isNew)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'NEW',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            if (locked)
              const Icon(
                Icons.lock_outline_rounded,
                size: 18,
                color: AppColors.textMuted,
              )
            else if (!danger)
              Icon(
                expanded == null
                    ? Icons.chevron_right_rounded
                    : (expanded!
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded),
                size: 22,
                color: AppColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Opens the share sheet with a short intro and the person's invite link
/// (when the referral programme is on). Where there is no share sheet the
/// text is copied instead.
Future<void> shareProfile(
  BuildContext context,
  WidgetRef ref, {
  required String name,
  required bool isMentor,
}) async {
  var text = isMentor
      ? "I'm $name, a mentor on Uniscope. Ask me about college life."
      : "I'm $name on Uniscope: real mentors, real insights, right colleges.";
  try {
    final summary = await ref
        .read(referralsProvider.future)
        .timeout(const Duration(seconds: 2));
    if (summary.enabled && (summary.link ?? '').isNotEmpty) {
      text = '$text\n\nJoin me: ${summary.link}';
    } else {
      text = '$text\n\nGet the app: https://uniscope.in/download';
    }
  } catch (_) {
    text = '$text\n\nGet the app: https://uniscope.in/download';
  }
  try {
    final res = await SharePlus.instance.share(ShareParams(text: text));
    if (res.status != ShareResultStatus.unavailable) return;
  } catch (_) {
    // fall through to copying
  }
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showAppSnackBar(context, 'Profile link copied');
}

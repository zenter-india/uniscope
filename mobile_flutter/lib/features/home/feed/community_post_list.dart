import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/community_api.dart';
import '../../../core/network/mentors_api.dart' show Mentor;
import '../../../core/network/sessions_api.dart' show kCallSlotMinutes;
import '../../../core/network/wallet_api.dart'
    show slotUniminutes, uniminutesLabel;
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/app_widgets.dart';
import '../../mentors/mentor_list_screen.dart'
    show kNoMentorFilters, mentorsListProvider, startChatWithMentor;
import '../../sessions/call_request_sheet.dart' show showCallRequestSheet;
import 'coach_targets.dart';
import 'community_feed_controller.dart';
import 'scope_comments_sheet.dart';
import 'scope_post.dart';
import 'scope_post_card.dart';
import 'scope_post_tile.dart';
import 'share_post.dart';

/// A list of posts with every action wired up (Spark, comments, save,
/// share, edit, delete, report). Used by the Home feed and by the My posts
/// and Saved posts pages. Not scrollable itself: put it inside a scroll view.
class CommunityPostList extends ConsumerStatefulWidget {
  const CommunityPostList({
    super.key,
    required this.filter,
    this.inserts = const {},
    this.grid = false,
  });
  final FeedFilter filter;

  /// Show the posts as small square tiles, two to a row (My posts and Saved
  /// posts), instead of the full cards the Home feed uses.
  final bool grid;

  /// Cards to show between posts: the key is how many posts come before it
  /// (2 = after the second post). Used by Home for the question of the day, a
  /// mentor to meet and so on, spaced out so the feed isn't crowded.
  final Map<int, Widget> inserts;

  @override
  ConsumerState<CommunityPostList> createState() => _CommunityPostListState();
}

class _CommunityPostListState extends ConsumerState<CommunityPostList> {
  CommunityFeedController get _list =>
      ref.read(communityFeedProvider(widget.filter).notifier);

  Future<void> _delete(ScopePost p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text('It will be removed from the feed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _list.remove(p.id);
    try {
      await ref.read(communityApiProvider).delete(p.id);
      if (mounted) showAppSnackBar(context, 'Post deleted.');
    } on CommunityException catch (e) {
      await _list.refresh();
      if (mounted) showAppSnackBar(context, e.message);
    }
  }

  /// A tile opens the whole post. Coming back, the list is refreshed so counts
  /// (and a post that was un-saved there) are up to date.
  Future<void> _open(ScopePost p) async {
    await context.push('/community/post/${p.id}');
    if (mounted) await _list.refresh();
  }

  Widget _tiles(List<ScopePost> posts) {
    const gap = AppSpacing.sm + 2;
    return LayoutBuilder(
      builder: (context, c) {
        final w = tileWidth(c.maxWidth, gap);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final p in posts)
              SizedBox(
                width: w,
                height: w,
                child: ScopePostTile(
                  key: ValueKey(p.id),
                  post: p,
                  onOpen: () => _open(p),
                  onDelete: p.mine ? () => _delete(p) : null,
                  onReport: p.mine
                      ? null
                      : () => showCommunityReportSheet(context, postId: p.id),
                  onUnsave: p.saved && !p.mine ? () => _save(p) : null,
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _share(ScopePost p) async {
    final copied = await sharePost(ref, p);
    if (!mounted || !copied) return;
    showAppSnackBar(context, 'Copied. Paste it anywhere to share.');
  }

  /// Opens the call-request sheet for the mentor who wrote [p].
  void _talk(ScopePost p, List<Mentor> mentors) {
    final windows = mentors
        .where((m) => m.id == p.author.id)
        .map((m) => m.availableDays)
        .firstOrNull;
    showCallRequestSheet(
      context,
      ref,
      mentorId: p.author.id,
      mentorName: p.author.displayName.split(' ').first,
      mentorWindows: windows ?? const [],
    );
  }

  Future<void> _comments(ScopePost p) async {
    final count = await showScopeComments(context, p);
    if (count != null && mounted) _list.setCommentCount(p.id, count);
  }

  Future<void> _react(ScopePost p, Reaction? r) async {
    final err = await _list.react(p, r);
    if (err != null && mounted) showAppSnackBar(context, err);
  }

  Future<void> _vote(ScopePost p, String optionId) async {
    final err = await _list.votePoll(p, optionId);
    if (err != null && mounted) showAppSnackBar(context, err);
  }

  Future<void> _save(ScopePost p) async {
    final err = await _list.toggleSave(p);
    if (!mounted) return;
    if (err != null) {
      showAppSnackBar(context, err);
    } else if (!p.saved) {
      showAppSnackBar(context, 'Saved. Find it in Saved posts.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(communityFeedProvider(widget.filter));
    final posts = state.posts;
    // A "Talk to …" button shows under a mentor's post when they are taking
    // call bookings. Only aspirants book calls.
    final isAspirant =
        ref.watch(authControllerProvider).user?.role == UserRole.aspirant;
    final mentors = isAspirant
        ? (ref.watch(mentorsListProvider(kNoMentorFilters)).asData?.value ??
              const <Mentor>[])
        : const <Mentor>[];
    final callsOn = {
      for (final m in mentors)
        if (m.isAvailable) m.id,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.loading && posts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.error != null && posts.isEmpty)
          _ListMessage(
            text: state.error!,
            action: 'Try again',
            onAction: _list.refresh,
          )
        else if (posts.isEmpty)
          _ListMessage(
            text: switch (widget.filter) {
              FeedFilter.saved =>
                'Nothing saved yet. Tap the bookmark on a post to keep it here.',
              FeedFilter.mine =>
                "You haven't posted yet. Share what you know from Home.",
              FeedFilter.all => 'No posts yet. Be the first to share.',
            },
          ),
        if (widget.grid && posts.isNotEmpty)
          _tiles(posts)
        else
          for (final (i, p) in posts.indexed) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: ScopePostCard(
                key: ValueKey(p.id),
                post: p,
                // The first post is the one the first-time tour points at.
                reactKey: i == 0 ? CoachTargets.react : null,
                commentKey: i == 0 ? CoachTargets.comment : null,
                onReact: (r) => _react(p, r),
                onSave: () => _save(p),
                onShare: () => _share(p),
                talkLabel:
                    isAspirant && !p.mine && callsOn.contains(p.author.id)
                    ? 'Talk to ${p.author.displayName.split(' ').first} · ${uniminutesLabel(slotUniminutes(kCallSlotMinutes.first))}'
                    : null,
                onTalk: () => _talk(p, mentors),
                onComments: () => _comments(p),
                onVote: p.poll == null
                    ? null
                    : (optionId) => _vote(p, optionId),
                onDelete: p.mine ? () => _delete(p) : null,
                onReport: p.mine
                    ? null
                    : () => showCommunityReportSheet(context, postId: p.id),
                // A mentor's avatar and name open their profile; the menu can start a chat.
                onOpenAuthor: p.author.isMentor && !p.mine
                    ? () => context.push('/mentors/${p.author.id}')
                    : null,
                onChatAuthor: p.author.isMentor && !p.mine
                    ? () => startChatWithMentor(context, ref, p.author.id)
                    : null,
              ),
            ),
            if (widget.inserts[i + 1] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: widget.inserts[i + 1],
              ),
          ],
        if (state.next != null)
          Center(
            child: state.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: CircularProgressIndicator(),
                  )
                : TextButton(
                    onPressed: _list.loadMore,
                    child: const Text('Show more posts'),
                  ),
          )
        else if (posts.isNotEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MiniLens(color: AppColors.textMuted),
                  SizedBox(width: 8),
                  Text(
                    'You are all caught up',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ListMessage extends StatelessWidget {
  const _ListMessage({required this.text, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Center(
        child: Column(
          children: [
            const MiniLens(color: AppColors.textMuted, size: 34),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ),
      ),
    );
  }
}

/// The My posts / Saved posts page.
class CommunityPostsPage extends ConsumerWidget {
  const CommunityPostsPage({super.key, required this.filter});
  final FeedFilter filter;

  static Future<void> open(BuildContext context, FeedFilter filter) =>
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => CommunityPostsPage(filter: filter),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      appBar: AppBar(title: Text(filter.title)),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(communityFeedProvider(filter).notifier).refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: CommunityPostList(filter: filter, grid: true),
        ),
      ),
    );
  }
}

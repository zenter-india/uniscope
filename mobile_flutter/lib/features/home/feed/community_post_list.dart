import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/app_widgets.dart';
import 'community_feed_controller.dart';
import 'scope_comments_sheet.dart';
import 'scope_composer.dart';
import 'scope_post.dart';
import 'scope_post_card.dart';

/// A list of posts with every action wired up (Spark, comments, save,
/// share, edit, delete, report). Used by the Home feed and by the My posts
/// and Saved posts pages. Not scrollable itself: put it inside a scroll view.
class CommunityPostList extends ConsumerStatefulWidget {
  const CommunityPostList({super.key, required this.filter});
  final FeedFilter filter;

  @override
  ConsumerState<CommunityPostList> createState() => _CommunityPostListState();
}

class _CommunityPostListState extends ConsumerState<CommunityPostList> {
  CommunityFeedController get _list => ref.read(communityFeedProvider(widget.filter).notifier);

  Future<void> _edit(ScopePost p) async {
    final name = ref.read(authControllerProvider).user?.displayName ?? 'You';
    final post = await showScopeComposer(context, author: name, initialType: p.type, editing: p);
    if (post == null || !mounted) return;
    _list.upsert(post);
    showAppSnackBar(context, 'Post updated.');
  }

  Future<void> _delete(ScopePost p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text('It will be removed from the feed for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete')),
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

  void _share(ScopePost p) {
    final options = p.poll == null
        ? ''
        : '\n\n${[for (final o in p.poll!.options) '- ${o.text}'].join('\n')}';
    Clipboard.setData(
      ClipboardData(
        text: '${plainPostText(p.text)}$options\n\n- ${p.author.displayName} on Uniscope',
      ),
    );
    showAppSnackBar(context, 'Copied. Paste it anywhere to share.');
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.loading && posts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.error != null && posts.isEmpty)
          _ListMessage(text: state.error!, action: 'Try again', onAction: _list.refresh)
        else if (posts.isEmpty)
          _ListMessage(
            text: switch (widget.filter) {
              FeedFilter.saved => 'Nothing saved yet. Tap the bookmark on a post to keep it here.',
              FeedFilter.mine => "You haven't posted yet. Share what you know from Home.",
              FeedFilter.all => 'No posts yet. Be the first to share.',
            },
          ),
        for (final p in posts)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: ScopePostCard(
              key: ValueKey(p.id),
              post: p,
              onReact: (r) => _react(p, r),
              onSave: () => _save(p),
              onShare: () => _share(p),
              onComments: () => _comments(p),
              onVote: p.poll == null ? null : (optionId) => _vote(p, optionId),
              onEdit: p.mine ? () => _edit(p) : null,
              onDelete: p.mine ? () => _delete(p) : null,
              onReport: p.mine ? null : () => showCommunityReportSheet(context, postId: p.id),
            ),
          ),
        if (state.next != null)
          Center(
            child: state.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: CircularProgressIndicator(),
                  )
                : TextButton(onPressed: _list.loadMore, child: const Text('Show more posts')),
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
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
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
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
            if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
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
        MaterialPageRoute<void>(builder: (_) => CommunityPostsPage(filter: filter)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      appBar: AppBar(title: Text(filter.title)),
      body: RefreshIndicator(
        onRefresh: () => ref.read(communityFeedProvider(filter).notifier).refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: CommunityPostList(filter: filter),
        ),
      ),
    );
  }
}

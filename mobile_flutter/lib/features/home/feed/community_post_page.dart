import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import '../../mentors/mentor_list_screen.dart' show startChatWithMentor;
import 'scope_comments_sheet.dart';
import 'scope_post.dart';
import 'scope_post_card.dart';
import 'share_post.dart';

/// One community post on its own page. Opened when someone taps a notification
/// ("Anu commented on your post", "Your post reached 25 Sparks"), so they land
/// on the post and not just on the Home feed. With [openComments] the comments
/// open straight away (for a comment or reply notification).
class CommunityPostPage extends ConsumerStatefulWidget {
  const CommunityPostPage({
    super.key,
    required this.postId,
    this.openComments = false,
  });

  final String postId;
  final bool openComments;

  @override
  ConsumerState<CommunityPostPage> createState() => _CommunityPostPageState();
}

class _CommunityPostPageState extends ConsumerState<CommunityPostPage> {
  ScopePost? _post;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await ref.read(communityApiProvider).post(widget.postId);
      if (!mounted) return;
      setState(() {
        _post = p;
        _loading = false;
      });
      if (widget.openComments) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _comments();
        });
      }
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.status == 404
            ? 'This post is no longer available.'
            : e.message;
        _loading = false;
      });
    }
  }

  Future<void> _react(Reaction? next) async {
    final p = _post;
    if (p == null || next == p.myReaction) return;
    final counts = Map<Reaction, int>.from(p.counts);
    if (p.myReaction != null) {
      counts[p.myReaction!] = (counts[p.myReaction!] ?? 1) - 1;
    }
    if (next != null) counts[next] = (counts[next] ?? 0) + 1;
    setState(
      () => _post = p.copyWith(
        counts: counts,
        myReaction: next,
        clearReaction: next == null,
      ),
    );
    try {
      final res = await ref.read(communityApiProvider).react(p.id, next);
      if (!mounted) return;
      setState(
        () => _post = _post?.copyWith(
          counts: res.counts,
          myReaction: res.mine,
          clearReaction: res.mine == null,
        ),
      );
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() => _post = p);
      showAppSnackBar(context, e.message);
    }
  }

  Future<void> _save() async {
    final p = _post;
    if (p == null) return;
    final saved = !p.saved;
    setState(() => _post = p.copyWith(saved: saved));
    try {
      await ref.read(communityApiProvider).setSaved(p.id, saved);
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() => _post = p);
      showAppSnackBar(context, e.message);
    }
  }

  Future<void> _vote(String optionId) async {
    final p = _post;
    final poll = p?.poll;
    if (p == null || poll == null || poll.closed || poll.myVote == optionId)
      return;
    setState(() => _post = p.copyWith(poll: poll.withVote(optionId)));
    try {
      final res = await ref.read(communityApiProvider).vote(p.id, optionId);
      if (!mounted) return;
      setState(() => _post = _post?.copyWith(poll: res));
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() => _post = p);
      showAppSnackBar(context, e.message);
    }
  }

  Future<void> _comments() async {
    final p = _post;
    if (p == null) return;
    final count = await showScopeComments(context, p);
    if (count != null && mounted)
      setState(() => _post = _post?.copyWith(commentCount: count));
  }

  Future<void> _share() async {
    final p = _post;
    if (p == null) return;
    final copied = await sharePost(ref, p);
    if (!mounted || !copied) return;
    showAppSnackBar(context, 'Copied. Paste it anywhere to share.');
  }

  @override
  Widget build(BuildContext context) {
    final p = _post;
    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      appBar: AppBar(title: const Text('Post')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MiniLens(color: AppColors.textMuted, size: 34),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go('/home'),
                      child: const Text('Back'),
                    ),
                  ],
                ),
              ),
            )
          : p == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: ScopePostCard(
                key: ValueKey(p.id),
                post: p,
                onReact: _react,
                onSave: _save,
                onShare: _share,
                onComments: _comments,
                onVote: p.poll == null ? null : _vote,
                onReport: p.mine
                    ? null
                    : () => showCommunityReportSheet(context, postId: p.id),
                onOpenAuthor: p.author.isMentor && !p.mine
                    ? () => context.push('/mentors/${p.author.id}')
                    : null,
                onChatAuthor: p.author.isMentor && !p.mine
                    ? () => startChatWithMentor(context, ref, p.author.id)
                    : null,
              ),
            ),
    );
  }
}

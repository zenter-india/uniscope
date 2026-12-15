import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/community_api.dart';
import '../../../core/network/reports_api.dart'
    show ReportReason, ReportReasonValue;
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'contact_info.dart';
import 'scope_composer.dart' show BlockedWordsBanner;
import 'scope_post.dart';

/// Opens a post's comments. Returns the post's comment count when closed, so
/// the card can update without reloading the feed.
Future<int?> showScopeComments(BuildContext context, ScopePost post) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CommentsSheet(post: post),
  );
}

class _CommentsSheet extends ConsumerStatefulWidget {
  const _CommentsSheet({required this.post});
  final ScopePost post;

  @override
  ConsumerState<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<_CommentsSheet> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _comments = <ScopeComment>[];
  String? _next;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  List<String> _serverFlagged = const [];
  bool _serverContact = false;
  late int _count = widget.post.commentCount;

  /// The comment being replied to (a reply goes under its top-level comment).
  ScopeComment? _replyTo;

  @override
  void initState() {
    super.initState();
    _input.addListener(
      () => setState(() {
        _serverFlagged = const [];
        _serverContact = false;
      }),
    );
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    try {
      final page = await ref
          .read(communityApiProvider)
          .comments(widget.post.id, cursor: more ? _next : null);
      if (!mounted) return;
      setState(() {
        if (!more) _comments.clear();
        _comments.addAll(page.comments);
        _next = page.next;
        _loading = false;
        _error = null;
      });
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  ScopeComment? _topLevelOf(ScopeComment c) {
    final id = c.parentId ?? c.id;
    for (final t in _comments) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _startReply(ScopeComment c) {
    setState(() => _replyTo = c);
    _focus.requestFocus();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final replyTo = _replyTo;
    setState(() => _sending = true);
    try {
      final c = await ref
          .read(communityApiProvider)
          .addComment(widget.post.id, text, parentId: replyTo?.id);
      if (!mounted) return;
      setState(() {
        if (c.parentId != null) {
          _topLevelOf(c)?.replies.add(c);
        } else if (c.isAnswer) {
          // A mentor's answer goes with the other answers, ahead of the rest.
          final firstOther = _comments.indexWhere((x) => !x.isAnswer);
          _comments.insert(firstOther < 0 ? _comments.length : firstOther, c);
        } else {
          _comments.add(c);
        }
        _count++;
        _input.clear();
        _replyTo = null;
        _sending = false;
      });
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _serverFlagged = e.blockedWords;
        _serverContact = e.isContact;
      });
      if (e.blockedWords.isEmpty) showAppSnackBar(context, e.message);
    }
  }

  Future<void> _delete(ScopeComment c) async {
    final top = c.isReply ? _topLevelOf(c) : null;
    final i = c.isReply
        ? (top?.replies.indexOf(c) ?? -1)
        : _comments.indexOf(c);
    final removed = c.isReply ? 1 : c.totalCount;
    setState(() {
      if (c.isReply) {
        top?.replies.remove(c);
      } else {
        _comments.remove(c);
      }
      _count -= removed;
      if (_replyTo?.id == c.id || _replyTo?.parentId == c.id) _replyTo = null;
    });
    try {
      await ref.read(communityApiProvider).deleteComment(c.id);
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        if (c.isReply) {
          top?.replies.insert(i.clamp(0, top.replies.length), c);
        } else {
          _comments.insert(i.clamp(0, _comments.length), c);
        }
        _count += removed;
      });
      showAppSnackBar(context, e.message);
    }
  }

  /// Opens a mentor's profile (closing the comments first).
  void _openMentor(CommunityAuthor a) {
    if (!a.isMentor) return;
    final router = GoRouter.of(context);
    Navigator.of(context).pop(_count);
    router.push('/mentors/${a.id}');
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final matcher = ref.watch(blockedWordsMatcherProvider).value;
    final flagged = {
      ...?matcher?.find(_input.text),
      if (!_serverContact) ..._serverFlagged,
    }.toList();
    final contacts = {
      ...findContactInfo(_input.text),
      if (_serverContact) ..._serverFlagged,
    }.toList();
    final banned = ref.watch(communityBannedProvider).value ?? false;
    final canSend =
        _input.text.trim().isNotEmpty && contacts.isEmpty && !_sending;
    final isAsk = widget.post.type == PostType.ask;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_count);
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _count == 1 ? '1 comment' : '$_count comments',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(_count),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.border),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    : _comments.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            isAsk
                                ? 'No answers yet. Mentors can be the first to help.'
                                : 'No comments yet. Start the conversation.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        itemCount: _comments.length + (_next != null ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == _comments.length) {
                            return TextButton(
                              onPressed: () => _load(more: true),
                              child: const Text('Load more comments'),
                            );
                          }
                          final c = _comments[i];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _CommentTile(
                                comment: c,
                                canReply: !banned,
                                onReply: () => _startReply(c),
                                onOpenAuthor: () => _openMentor(c.author),
                                onDelete: c.canDelete ? () => _delete(c) : null,
                                onReport: c.mine
                                    ? null
                                    : () => showCommunityReportSheet(
                                        context,
                                        postId: widget.post.id,
                                        commentId: c.id,
                                      ),
                              ),
                              for (final r in c.replies)
                                Padding(
                                  padding: const EdgeInsets.only(left: 30),
                                  child: _CommentTile(
                                    comment: r,
                                    small: true,
                                    canReply: !banned,
                                    onReply: () => _startReply(r),
                                    onOpenAuthor: () => _openMentor(r.author),
                                    onDelete: r.canDelete
                                        ? () => _delete(r)
                                        : null,
                                    onReport: r.mine
                                        ? null
                                        : () => showCommunityReportSheet(
                                            context,
                                            postId: widget.post.id,
                                            commentId: r.id,
                                          ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
              ),
              if (flagged.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: BlockedWordsBanner(words: flagged),
                ),
              if (contacts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: BlockedWordsBanner(words: contacts, contact: true),
                ),
              if (_replyTo != null)
                Container(
                  width: double.infinity,
                  color: AppColors.primaryLight,
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.reply_rounded,
                        size: 16,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Replying to ${_replyTo!.author.displayName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cancel reply',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _replyTo = null),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 1, color: AppColors.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
                child: banned
                    ? const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          "You can't comment in the community right now.",
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _input,
                              focusNode: _focus,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: kMaxCommentChars,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                hintText: _replyTo != null
                                    ? 'Write a reply'
                                    : (isAsk
                                          ? 'Write an answer'
                                          : 'Write a comment'),
                                counterText: '',
                                isDense: true,
                                filled: true,
                                fillColor: AppColors.primaryLight,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: const BorderSide(
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            tooltip: 'Send',
                            onPressed: canSend ? _send : null,
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.primary,
                            ),
                            icon: _sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.send_rounded,
                                    size: 18,
                                    color: Colors.white,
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

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.onReply,
    required this.onOpenAuthor,
    this.canReply = true,
    this.small = false,
    this.onDelete,
    this.onReport,
  });

  final ScopeComment comment;
  final bool canReply;
  final bool small;
  final VoidCallback onReply;
  final VoidCallback onOpenAuthor;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final a = comment.author;
    final answer = comment.isAnswer;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: a.isMentor && !comment.mine ? onOpenAuthor : null,
            child: AppAvatar(
              name: a.displayName,
              size: small ? 26 : 32,
              solid: true,
              avatarUrl: a.avatarUrl,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: BoxDecoration(
                    color: answer
                        ? const Color(0xFFE1F5EE)
                        : const Color(0xFFF4F7F7),
                    borderRadius: BorderRadius.circular(16),
                    border: answer
                        ? Border.all(color: const Color(0xFF9FE1CB))
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (answer) ...[
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: Color(0xFF0F6E56),
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Mentor answer',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F6E56),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                      ],
                      Row(
                        children: [
                          Flexible(
                            child: GestureDetector(
                              onTap: a.isMentor && !comment.mine
                                  ? onOpenAuthor
                                  : null,
                              child: Text(
                                a.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          if (a.isMentor && a.isVerified && !answer) ...[
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.verified_rounded,
                              size: 13,
                              color: AppColors.primary,
                            ),
                          ],
                          Flexible(
                            child: Text(
                              '  ·  ${a.roleLabel}  ·  ${timeAgo(comment.createdAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        comment.text,
                        style: TextStyle(
                          fontSize: small ? 13.5 : 14,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canReply)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, top: 2),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onReply,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          'Reply',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onDelete != null || onReport != null)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: AppColors.textMuted,
              ),
              onSelected: (v) =>
                  v == 'delete' ? onDelete?.call() : onReport?.call(),
              itemBuilder: (_) => [
                if (onDelete != null)
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                if (onReport != null)
                  const PopupMenuItem(value: 'report', child: Text('Report')),
              ],
            ),
        ],
      ),
    );
  }
}

const _reportReasons = [
  ReportReason.abusiveLanguage,
  ReportReason.harassment,
  ReportReason.spam,
  ReportReason.impersonation,
  ReportReason.other,
];

/// Report a post, or one of its comments when [commentId] is given.
Future<void> showCommunityReportSheet(
  BuildContext context, {
  required String postId,
  String? commentId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ReportSheet(postId: postId, commentId: commentId),
  );
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.postId, this.commentId});
  final String postId;
  final String? commentId;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  ReportReason? _reason;
  final _details = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(communityApiProvider)
          .report(
            postId: widget.postId,
            commentId: widget.commentId,
            reason: reason,
            details: _details.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnackBar(context, 'Thanks. Our team will review it.');
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppSnackBar(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 14, 18, 18 + inset),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.commentId == null ? 'Report post' : 'Report comment',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              "Tell us what's wrong. The author won't know who reported it.",
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
            RadioGroup<ReportReason>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in _reportReasons)
                    RadioListTile<ReportReason>(
                      value: r,
                      contentPadding: EdgeInsets.zero,
                      title: Text(r.label),
                    ),
                ],
              ),
            ),
            TextField(
              controller: _details,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Anything else we should know? (optional)',
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _reason == null || _sending ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: const StadiumBorder(),
                ),
                child: _sending
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Send report',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

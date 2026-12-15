import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:uuid/uuid.dart';

import '../../core/network/chat_api.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import '../calls/call_overlay.dart';
import '../home/feed/scope_post.dart' show Reaction, reactionFromWire;
import '../home/feed/story_reply_card.dart';

const _uuid = Uuid();

// Clears the floating "On a call" mini bar (call_overlay.dart), which is a
// screen-wide overlay pinned near the bottom edge — on a normal tab screen
// it sits safely above the bottom nav bar, but a chat thread's composer
// lives in that exact same strip (directly above the bottom nav, with no
// nav bar of its own to separate them), so without this the bar renders on
// top of the composer and silently swallows every tap meant for it.
const _kMiniCallBarReserve = 78.0;

/// Shared message list + composer for both SessionChatScreen and
/// SupportChatScreen — replaces Stream Chat's StreamMessageListView /
/// StreamMessageInput (see migration/chat-supabase-realtime). Messages
/// persist via the authenticated REST API (onSend); live delivery is a
/// content-free Supabase Realtime Broadcast ping on [connection]'s topic —
/// on receiving one, this refetches history via [onRefetch] rather than
/// trusting anything in the broadcast payload itself, matching the
/// backend's deliberate "never put the message body on the open topic"
/// design (see ChatService).
class ChatThreadView extends StatefulWidget {
  const ChatThreadView({
    super.key,
    required this.connection,
    required this.currentUserId,
    required this.onSend,
    required this.onRefetch,
    required this.onLoadOlder,
    this.initialDraft,
    this.starterSuggestions,
    this.locked = false,
    this.onContactSupport,
  });

  /// True while the user's account is UNDER_REVIEW: the composer is replaced
  /// by a locked notice (history stays readable). The support chat never sets
  /// this, so "Contact support" always has somewhere to land.
  final bool locked;

  /// Opens the support thread from the locked notice.
  final VoidCallback? onContactSupport;

  /// Pre-fills the composer once, on first mount — used when a chat is
  /// started from a tapped sample question so the aspirant lands with the
  /// question already typed, ready to edit or send.
  final String? initialDraft;

  /// Conversation starters shown in the empty state only — the moment the
  /// thread has a single message (sent, received, or loaded from history on
  /// reopen) they're gone. Null / empty = plain empty state (support chat,
  /// or the mentor's side of a new student thread).
  final List<String>? starterSuggestions;

  final ChatConnection connection;
  final String currentUserId;
  final Future<ChatMessage> Function(String text, String clientMessageId)
  onSend;
  final Future<ChatConnection> Function() onRefetch;
  final Future<ChatConnection> Function(String beforeMessageId) onLoadOlder;

  @override
  State<ChatThreadView> createState() => _ChatThreadViewState();
}

class _ChatThreadViewState extends State<ChatThreadView>
    with WidgetsBindingObserver {
  late List<ChatMessage> _messages;
  late bool _hasMore;
  sb.SupabaseClient? _realtime;
  sb.RealtimeChannel? _channel;
  final _composerController = TextEditingController();
  final _scrollController = ScrollController();
  bool _sending = false;
  bool _loadingMore = false;
  bool _disposed = false;
  bool _resubscribePending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _messages = List.of(widget.connection.messages);
    _hasMore = widget.connection.hasMore;
    if (widget.initialDraft != null && widget.initialDraft!.trim().isNotEmpty) {
      _composerController.text = widget.initialDraft!;
    }
    _subscribe();
    _scrollController.addListener(_maybeLoadMore);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _subscribe() {
    final realtime = sb.SupabaseClient(
      widget.connection.supabaseUrl,
      widget.connection.supabaseAnonKey,
    );
    final channel = realtime.channel(widget.connection.broadcastTopic);
    // Assigned before `subscribe` so the status callback below can tell
    // whether it still belongs to the live channel.
    _realtime = realtime;
    _channel = channel;
    channel
        .onBroadcast(
          event: 'new_message',
          callback: (payload) => _onNewMessagePing(),
        )
        .subscribe((status, error) {
          // A late status from a channel we already replaced (e.g. the `closed`
          // fired by our own teardown) must not tear down its replacement.
          if (!identical(_channel, channel)) return;
          _onSubscribeStatusChanged(status, error);
        });
  }

  /// A dropped/failed subscription (network hiccup, backgrounded app,
  /// token/session churn) needs a fresh channel instance — the underlying
  /// package throws if `subscribe()` is called twice on the same one. Also
  /// refetches on the initial successful `subscribed` status, since a
  /// message can land in the gap between the REST history fetch and the
  /// subscription actually taking effect.
  void _onSubscribeStatusChanged(
    sb.RealtimeSubscribeStatus status,
    Object? error,
  ) {
    if (_disposed) return;
    switch (status) {
      case sb.RealtimeSubscribeStatus.subscribed:
        _onNewMessagePing();
      case sb.RealtimeSubscribeStatus.channelError:
      case sb.RealtimeSubscribeStatus.timedOut:
      case sb.RealtimeSubscribeStatus.closed:
        _scheduleResubscribe();
    }
  }

  void _scheduleResubscribe() {
    // `unsubscribe()` makes the package fire a `closed` status straight
    // back into [_onSubscribeStatusChanged], which lands here again. The
    // old order (unsubscribe, then clear `_channel`) recursed until the
    // stack overflowed (Sentry UNISCOPE-MOBILE-1 and its look-alikes). So
    // detach the channel first and ignore re-entry while a retry is queued.
    if (_resubscribePending) return;
    _resubscribePending = true;
    final channel = _channel;
    final realtime = _realtime;
    _channel = null;
    _realtime = null;
    channel?.unsubscribe();
    realtime?.dispose();
    Future.delayed(const Duration(seconds: 3), () {
      _resubscribePending = false;
      if (_disposed) return;
      _subscribe();
    });
  }

  /// Independent of the Realtime channel's own reconnect handling above —
  /// resuming from background is exactly when a channel is most likely to
  /// have silently dropped, so this is a second, simpler safety net that
  /// doesn't depend on the channel's own error callback having fired.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onNewMessagePing();
    }
  }

  Future<void> _onNewMessagePing() async {
    try {
      final refreshed = await widget.onRefetch();
      if (!mounted) return;
      setState(() {
        _messages = refreshed.messages;
        _hasMore = refreshed.hasMore;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } catch (_) {
      // transient network hiccup — next ping (or the user reopening the
      // screen) will catch up; nothing to show the user for a missed live
      // update when history is still correct on next real fetch.
    }
  }

  void _maybeLoadMore() {
    if (!_hasMore || _loadingMore || !_scrollController.hasClients) return;
    // Within 200px of the top edge — load the next page before the user
    // actually hits the end, so it feels continuous rather than a visible
    // stall-then-append.
    if (_scrollController.position.pixels <=
        _scrollController.position.minScrollExtent + 200) {
      _loadOlder();
    }
  }

  Future<void> _loadOlder() async {
    if (_messages.isEmpty) return;
    setState(() => _loadingMore = true);
    final oldestId = _messages.first.id;
    final oldOffset = _scrollController.offset;
    final oldMaxExtent = _scrollController.position.maxScrollExtent;
    try {
      final page = await widget.onLoadOlder(oldestId);
      if (!mounted) return;
      setState(() {
        _messages = [...page.messages, ..._messages];
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
      // Keep the visual scroll position stable after prepending older rows
      // above it — without this the list jumps to wherever the new content
      // pushed the viewport.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        final delta = _scrollController.position.maxScrollExtent - oldMaxExtent;
        _scrollController.jumpTo(oldOffset + delta);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      // Silent — the user can just keep scrolling to retry; a snackbar for
      // a background pagination fetch would be noisier than useful.
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  Future<void> _send() async {
    final text = _composerController.text.trim();
    if (text.isEmpty || _sending) return;
    _composerController.clear();
    await _sendWithRetryId(text, _uuid.v4());
  }

  /// Shared by a fresh send and a manual retry — a retry MUST reuse the
  /// same [clientMessageId] as the original attempt, not mint a new one,
  /// or the backend's idempotency dedup can't tell it apart from a genuine
  /// second message (see ChatService.sendMessage).
  ///
  /// Used to also `await widget.onRefetch()` after every send — a second,
  /// completely redundant full history fetch just to learn what the send
  /// itself had already returned, roughly doubling the time before a sent
  /// message appeared on screen. `onSend` now returns the created
  /// `ChatMessage` directly (the backend's `POST .../chat/messages` always
  /// returned it — nothing was ever discarded server-side, only in this
  /// callback's old `Future<void>` signature), so it's appended locally
  /// instead. Safe against duplication: a later realtime-ping-triggered
  /// refetch (see `_subscribe`) *replaces* `_messages` wholesale from the
  /// server's own list rather than appending, so it just confirms what's
  /// already showing.
  Future<void> _sendWithRetryId(String text, String clientMessageId) async {
    setState(() => _sending = true);
    try {
      final sent = await widget.onSend(text, clientMessageId);
      if (!mounted) return;
      // The sender's own client is also subscribed to this channel's
      // realtime broadcast topic, so the ping this same send triggers can
      // race this callback: if the ping-triggered refetch (see
      // _onNewMessagePing, which *replaces* _messages wholesale from the
      // server) lands first, `sent` is already in `_messages` by the time
      // we get here — appending unconditionally would duplicate it.
      setState(() {
        if (!_messages.any((m) => m.id == sent.id)) {
          _messages = [..._messages, sent];
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Could not send: $e',
        action: 'Retry',
        onAction: () => _sendWithRetryId(text, clientMessageId),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_maybeLoadMore);
    _channel?.unsubscribe();
    _realtime?.dispose();
    _composerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? _EmptyThread(
                  suggestions: widget.starterSuggestions,
                  onPick: (q) {
                    _composerController.text = q;
                    _composerController.selection = TextSelection.collapsed(
                      offset: q.length,
                    );
                    setState(() {});
                  },
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.md,
                  ),
                  itemCount: _messages.length + (_loadingMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (_loadingMore && index == 0) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    final message = _messages[index - (_loadingMore ? 1 : 0)];
                    return _MessageBubble(
                      message: message,
                      isMine: message.senderId == widget.currentUserId,
                    );
                  },
                ),
        ),
        AnimatedBuilder(
          animation: CallOverlayController.instance,
          builder: (context, child) {
            final callBarShowing =
                CallOverlayController.instance.isActive &&
                !CallOverlayController.instance.expanded;
            return SafeArea(
              top: false,
              minimum: EdgeInsets.only(
                bottom: callBarShowing ? _kMiniCallBarReserve : 0,
              ),
              child: child!,
            );
          },
          child: widget.locked
              ? _LockedComposer(onContactSupport: widget.onContactSupport)
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _composerController,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: 'Message',
                            filled: true,
                            fillColor: AppColors.background,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton(
                        onPressed: _sending ? null : _send,
                        icon: _sending
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.send_rounded,
                                color: AppColors.primary,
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

/// Replaces the composer while the account is UNDER_REVIEW.
class _LockedComposer extends StatelessWidget {
  const _LockedComposer({this.onContactSupport});
  final VoidCallback? onContactSupport;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            size: 20,
            color: AppColors.textMuted,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your profile is under review',
                  style: TextStyle(
                    fontSize: AppFont.sm,
                    fontWeight: AppFont.semibold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Contact Uniscope support to rectify.',
                  style: TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textMuted,
                  ),
                ),
                if (onContactSupport != null)
                  TextButton(
                    onPressed: onContactSupport,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      alignment: Alignment.centerLeft,
                    ),
                    child: const Text('Contact support'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown while a thread has zero messages. With [suggestions] it also
/// offers tap-to-compose conversation starters (a brand-new mentor chat);
/// without them it's just a gentle nudge (support chat, mentor side).
class _EmptyThread extends StatelessWidget {
  const _EmptyThread({required this.suggestions, required this.onPick});

  final List<String>? suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final starters = suggestions ?? const <String>[];
    if (starters.isEmpty) {
      return const Center(
        child: Text(
          'No messages yet — say hello!',
          style: TextStyle(color: AppColors.textMuted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'Say hello, or start with one of these',
            style: TextStyle(
              fontSize: AppFont.md,
              fontWeight: AppFont.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Tap a question to drop it into the message box, then edit or '
            'send it.',
            style: TextStyle(
              fontSize: AppFont.sm,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'Need ideas? Try asking:',
            style: TextStyle(
              fontSize: AppFont.sm,
              fontWeight: AppFont.semibold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final q in starters)
                InkWell(
                  onTap: () => onPick(q),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      q,
                      style: const TextStyle(
                        fontSize: AppFont.xs,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isMine});

  final ChatMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final story = message.story;
    final reaction = reactionFromWire(message.storyReaction);
    final bubble = _bubble(context, reaction);
    if (story == null) return bubble;
    // A reply to a story shows that story above the message.
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          StoryReplyCard(story: story, isMine: isMine, reaction: reaction),
          bubble,
        ],
      ),
    );
  }

  Widget _bubble(BuildContext context, Reaction? reaction) {
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMine ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMine ? 16 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 16),
          ),
          border: isMine ? null : Border.all(color: AppColors.border),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: isMine ? AppColors.textInverse : AppColors.textPrimary,
            fontSize: AppFont.sm,
          ),
        ),
      ),
    );
  }
}

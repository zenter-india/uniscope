import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../core/network/reviews_api.dart';
import '../../core/network/sessions_api.dart';
import '../../core/network/wallet_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../calls/call_overlay.dart' show CallOverlayController;
import '../mentors/mentor_list_screen.dart' show startChatWithMentor;
import '../wallet/low_balance_sheet.dart';
import '../wallet/wallet_screen.dart' show walletBalanceProvider;
import 'call_request_sheet.dart';
import 'call_time_windows.dart';
import 'cancel_deflection_sheet.dart';
import 'confirm_call_time_sheet.dart';
import 'custom_call_time_screen.dart';
import 'rate_mentor_sheet.dart';
import 'session_status.dart';

final sessionsListProvider = FutureProvider.autoDispose<List<Session>>(
  (ref) => ref.watch(sessionsApiProvider).list(),
);

/// Cost of the shortest bookable call slot, in Uniminutes — mirrors
/// SessionChatScreen's own `_minCallSlotUniminutes` (derived via
/// slotUniminutes(), not kCallSlotMinutes.first directly — slot prices
/// aren't 1 Uniminute-per-minute anymore, see wallet_api.dart) so the
/// Sessions-row call icon and the in-chat "Request a call" action refuse a
/// booking at the exact same balance instead of one letting the sheet open
/// only to fail at submit.
final _minCallSlotUniminutes = slotUniminutes(kCallSlotMinutes.first);

/// The newest thing that happened with one person: a request, or a message
/// in any chat with them (a story reply included). Rows are ordered by this,
/// so a chat that just got a message moves to the top, like WhatsApp.
DateTime _latestActivity(List<Session> g) {
  var latest = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  for (final s in g) {
    final req = DateTime.tryParse(s.requestedAt);
    if (req != null && req.isAfter(latest)) latest = req;
    final msg = s.lastMessageAt;
    if (msg != null && msg.isAfter(latest)) latest = msg;
  }
  return latest;
}

bool _isActiveStatus(SessionStatus status) =>
    status == SessionStatus.pending ||
    status == SessionStatus.accepted ||
    status == SessionStatus.ringing ||
    status == SessionStatus.inProgress;

const _kWeekdayAbbr = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _kMonthAbbr = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Compact chat-list timestamp: "now" / "8m" / "2:30 PM" (today) /
/// "Yesterday" / "Mon" (this week) / "Sep 3" (older).
String chatTimeLabel(DateTime dt) {
  final local = dt.toLocal();
  final now = DateTime.now();
  final mins = now.difference(local).inMinutes;
  if (mins < 1) return 'now';
  if (mins < 60) return '${mins}m';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final dayDiff = today.difference(day).inDays;
  if (dayDiff == 0) return clockLabel(local);
  if (dayDiff == 1) return 'Yesterday';
  if (dayDiff < 7) return _kWeekdayAbbr[local.weekday - 1];
  return '${_kMonthAbbr[local.month - 1]} ${local.day}';
}

/// The subtitle for a grouped Sessions-tab row — WhatsApp-style, no dot.
/// [viewerIsMentor] says which side of `latest` is "me".
///
/// A chat message preview wins whenever there is one: the message text,
/// prefixed "You: " when the viewer sent it, with a relative time. Otherwise
/// (2026-09-09 removed a status fallback here entirely — "both roles
/// name-only unless there's a message" — **partially restored 2026-09-13,
/// scoped to calls only, per explicit request to bring back a minimal call
/// status line**): a call with no message on top of it shows a short,
/// per-role `sessionStatusView` label ("Instant call", "Missed", "Call
/// ended", …) instead of a blank row — still no colour/dot, just the same
/// plain muted text a message preview would use. A brand-new, still-empty
/// chat thread stays blank — nothing has happened there to summarize.
({String text, Color? dotColor, String? time}) _rowSubtitle(
  Session latest, {
  required bool viewerIsMentor,
}) {
  final hasMsg =
      latest.type == 'CHAT' && (latest.lastMessageText ?? '').trim().isNotEmpty;
  if (hasMsg) {
    final myId = viewerIsMentor ? latest.mentorId : latest.aspirantId;
    final mine = latest.lastMessageSenderId == myId;
    return (
      text: mine ? 'You: ${latest.lastMessageText}' : latest.lastMessageText!,
      dotColor: null,
      time: latest.lastMessageAt == null
          ? null
          : chatTimeLabel(latest.lastMessageAt!),
    );
  }
  if (latest.type == 'AUDIO_CALL') {
    final status = sessionStatusView(
      latest,
      isMentor: viewerIsMentor,
      style: SessionStatusStyle.compact,
    );
    return (
      text: status.label,
      dotColor: null,
      time: chatTimeLabel(DateTime.parse(latest.requestedAt)),
    );
  }
  return (text: '', dotColor: null, time: null);
}

/// Renders a [_rowSubtitle] result — optional status dot, the preview /
/// status text (ellipsised), and an optional relative time pinned to the
/// right. Shared by the aspirant and mentor grouped rows. [unread] bolds
/// both the preview text and the time — the second, at-a-glance signal
/// alongside the row's own unread-count badge.
class _SubtitleRow extends StatelessWidget {
  const _SubtitleRow({required this.sub, this.unread = false});
  final ({String text, Color? dotColor, String? time}) sub;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    if (sub.text.isEmpty && sub.time == null) return const SizedBox.shrink();
    return Row(
      children: [
        if (sub.dotColor != null) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: sub.dotColor,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            sub.text,
            style: TextStyle(
              fontSize: AppFont.xs,
              color: unread ? AppColors.textPrimary : AppColors.textSecondary,
              fontWeight: unread ? AppFont.semibold : AppFont.regular,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
        if (sub.time != null) ...[
          const SizedBox(width: 6),
          Text(
            sub.time!,
            style: TextStyle(
              fontSize: 10,
              color: unread ? AppColors.primary : AppColors.textMuted,
              fontWeight: unread ? AppFont.bold : AppFont.regular,
            ),
          ),
        ],
      ],
    );
  }
}

/// Total unread messages across every CHAT session in a grouped row — the
/// number a row's own chat-icon badge shows. AUDIO_CALL sessions never
/// carry unreadCount (it's chat-only), so filtering isn't strictly
/// necessary, but keeps the intent explicit.
int _groupUnreadCount(List<Session> sessions) => sessions
    .where((s) => s.type == 'CHAT')
    .fold(0, (sum, s) => sum + s.unreadCount);

/// The one CALL session a grouped mentor row should show an action for,
/// picked from that student's active sessions by urgency: a call awaiting the
/// mentor's decision → a live call to join → nothing. Chat is NOT considered
/// here — every mentor row now carries a persistent chat icon of its own, so
/// "open the chat" is always one tap regardless of what call is pending.
/// Returns null when there's no actionable call; the row then shows just the
/// chat icon, and tapping the row body opens the call history.
Session? _pickPrimaryCall(List<Session> active) {
  bool isCall(Session s) => s.type == 'AUDIO_CALL';
  Session? lastWhere(bool Function(Session) test) {
    final hits = active.where(test);
    return hits.isEmpty ? null : hits.last;
  }

  return lastWhere((s) => isCall(s) && s.status == SessionStatus.pending) ??
      lastWhere(
        (s) =>
            isCall(s) &&
            (s.status == SessionStatus.accepted ||
                s.status == SessionStatus.ringing ||
                s.status == SessionStatus.inProgress),
      );
}

/// Groups currently-actionable sessions (pending/accepted/ringing/in
/// progress) with the same counterpart into a single list entry, so a
/// Aspirant-side grouping: collapses EVERY session with the same mentor into
/// one group — active or not — so the Sessions tab shows a single row per
/// mentor relationship instead of one row per historical chat/call. Per
/// explicit product decision: a student doesn't need a scrolling list of
/// every past session with the same mentor here; the full history for that
/// relationship now lives inside that mentor's own chat screen (see
/// SessionChatScreen's history action), reachable with one tap from the row
/// this produces.
List<List<Session>> _groupAllSessionsByCounterpart(List<Session> sessions) {
  final result = <List<Session>>[];
  final groupIndex = <String, int>{};
  for (final session in sessions) {
    final existingIndex = groupIndex[session.mentorId];
    if (existingIndex != null) {
      result[existingIndex].add(session);
    } else {
      groupIndex[session.mentorId] = result.length;
      result.add([session]);
    }
  }
  return result;
}

/// Mentor-side grouping (2026-09-07, per explicit follow-up request —
/// supersedes the earlier "mentors deliberately unaffected" decision below,
/// which only ever collapsed a student's *active* sessions and left every
/// past chat/call with a repeat student as its own separate card, reading as
/// a wall of near-duplicate rows for anyone with a few sessions). Mirrors
/// [_groupAllSessionsByCounterpart] exactly, just keyed by the student
/// (`aspirantId`) instead of the mentor — every session with the same
/// student collapses into one group, active or not.
List<List<Session>> _groupAllSessionsByStudent(List<Session> sessions) {
  final result = <List<Session>>[];
  final groupIndex = <String, int>{};
  for (final session in sessions) {
    final existingIndex = groupIndex[session.aspirantId];
    if (existingIndex != null) {
      result[existingIndex].add(session);
    } else {
      groupIndex[session.aspirantId] = result.length;
      result.add([session]);
    }
  }
  return result;
}

final hasReviewedProvider = FutureProvider.autoDispose.family<bool, String>(
  (ref, sessionId) => ref.watch(reviewsApiProvider).hasReviewed(sessionId),
);

/// Sessions tab: every booking the current user is a party to — as aspirant
/// or mentor — with role-appropriate actions (mentor: accept/reject; aspirant:
/// cancel / join call / open chat).
class SessionListScreen extends ConsumerWidget {
  const SessionListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionsListProvider);
    final user = ref.watch(authControllerProvider).user;
    // The official Uniscope account starts chats (it sits in the mentor seat
    // of each one), so it reads its list like a mentor's incoming chats — but
    // it takes no calls, so no "Calls" switch, and it has its own New message.
    final isOfficial = user?.isOfficial ?? false;
    final isMentorAccount = user?.role == UserRole.mentor || isOfficial;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        leading: const AppBarLogo(),
        title: const Text('Sessions'),
        // GradientAppBar is a neutral near-white bar now — a white bell was
        // invisible on it (same as home_screen.dart's own bell).
        actions: [
          if (isOfficial)
            IconButton(
              icon: const Icon(
                Icons.add_comment_rounded,
                color: AppColors.primary,
              ),
              tooltip: 'New message',
              onPressed: () => context.push('/official/new-message'),
            ),
          if (isMentorAccount && !isOfficial) ...[
            const MentorCallsToggleChip(),
            const SizedBox(width: AppSpacing.sm),
          ],
          const NotificationBell(color: AppColors.textPrimary),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (!isOfficial)
              _SupportChatEntry(onTap: () => context.push('/help')),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () => ref.refresh(sessionsListProvider.future),
                child: sessionsAsync.when(
                  loading: () => ListView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: const [SkeletonCard(), SkeletonCard()],
                  ),
                  error: (err, _) => ListView(
                    children: [
                      EmptyState(
                        icon: Icons.wifi_off_rounded,
                        title: 'Could not load sessions',
                        message: 'Check your connection and pull to refresh.',
                        actionLabel: 'Retry',
                        onAction: () => ref.invalidate(sessionsListProvider),
                      ),
                    ],
                  ),
                  data: (sessions) => sessions.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 80),
                            isOfficial
                                ? EmptyState(
                                    icon: Icons.forum_rounded,
                                    title: 'No chats yet',
                                    message:
                                        'Start a chat with a student or mentor. It is messages only: the official account takes no calls.',
                                    actionLabel: 'New message',
                                    onAction: () =>
                                        context.push('/official/new-message'),
                                  )
                                : isMentorAccount
                                ? const EmptyState(
                                    icon: Icons.forum_rounded,
                                    title: 'No sessions yet',
                                    message:
                                        'Sessions will show up here once an aspirant books a chat or call with you, or when you message another mentor.',
                                  )
                                : EmptyState(
                                    icon: Icons.forum_rounded,
                                    title: 'No sessions yet',
                                    message:
                                        'Book a chat or audio call with a mentor to get started.',
                                    actionLabel: 'Find a Mentor',
                                    onAction: () => context.go('/mentors'),
                                  ),
                          ],
                        )
                      : isMentorAccount
                      ? _MentorSessions(sessions: sessions)
                      : _AspirantSessions(sessions: sessions),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aspirant Sessions body: one row per mentor relationship, in a single
/// hairline-divided card (see [_AspirantMentorRow]). Mentors with a live or
/// pending session float to the top; the rest follow by recency. History
/// within a relationship lives inside that mentor's chat screen.
class _AspirantSessions extends StatelessWidget {
  const _AspirantSessions({required this.sessions});
  final List<Session> sessions;

  @override
  Widget build(BuildContext context) {
    final groups = _groupAllSessionsByCounterpart(sessions);

    groups.sort((a, b) {
      final aActive = a.any((s) => _isActiveStatus(s.status));
      final bActive = b.any((s) => _isActiveStatus(s.status));
      if (aActive != bActive) return aActive ? -1 : 1;
      return _latestActivity(b).compareTo(_latestActivity(a));
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < groups.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.border,
                  ),
                _AspirantMentorRow(sessions: groups[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Mentor Sessions body: one row per student relationship, same shape as
/// [_AspirantSessions] on the other side (see [_groupAllSessionsByStudent]).
/// Students with a live/pending session float to the top; the rest follow by
/// recency.
class _MentorSessions extends ConsumerWidget {
  const _MentorSessions({required this.sessions});
  final List<Session> sessions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A session where THIS mentor holds the "aspirant" seat is a chat they
    // started with another mentor from the Mentors tab. Those show in the
    // same row the aspirant sees (grouped by the other mentor, Call = coming
    // soon); everything else is a student reaching out, as before.
    final myId = ref.watch(authControllerProvider).user?.id;
    final incoming = sessions.where((s) => s.aspirantId != myId).toList();
    final outgoing = sessions.where((s) => s.aspirantId == myId).toList();

    final groups =
        <({List<Session> sessions, bool peer})>[
          for (final g in _groupAllSessionsByStudent(incoming))
            (sessions: g, peer: false),
          for (final g in _groupAllSessionsByCounterpart(outgoing))
            (sessions: g, peer: true),
        ]..sort((a, b) {
          final aActive = a.sessions.any((s) => _isActiveStatus(s.status));
          final bActive = b.sessions.any((s) => _isActiveStatus(s.status));
          if (aActive != bActive) return aActive ? -1 : 1;
          return _latestActivity(
            b.sessions,
          ).compareTo(_latestActivity(a.sessions));
        });

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < groups.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.border,
                  ),
                groups[i].peer
                    ? _AspirantMentorRow(
                        sessions: groups[i].sessions,
                        peerChat: true,
                      )
                    : _MentorStudentRow(sessions: groups[i].sessions),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One student relationship on the mentor's Sessions tab — avatar, name, a
/// status subtitle, and a trailing action group: a persistent **chat icon**
/// (always — open the thread with this student, or start one if they've only
/// ever had a call, via the mentor-initiated `POST /sessions/chat-with/:id`)
/// followed by the one CALL action that needs attention right now
/// (Reject/Accept for a pending call, Join for a live one — `_pickPrimaryCall`
/// + `_SessionActions` dense). With no pending/live call it's just the chat
/// icon; tapping the row body opens "History with {student}"
/// (`showMentorSessionHistory`, calls only). The mentor never *initiates* a
/// call and is never billed — Accept/Join drive the student's existing
/// booking exactly as before.
class _MentorStudentRow extends ConsumerWidget {
  const _MentorStudentRow({required this.sessions});
  final List<Session> sessions;

  /// Opens the chat with this student. Reuses the existing CHAT thread in the
  /// relationship if there is one; otherwise asks the backend to
  /// find-or-create it — allowed because this row only exists for a student
  /// the mentor already shares a session with.
  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    final existing =
        sessions
            .where(
              (s) =>
                  s.type == 'CHAT' &&
                  (s.status == SessionStatus.accepted ||
                      s.status == SessionStatus.inProgress ||
                      s.status == SessionStatus.completed),
            )
            .toList()
          ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
    if (existing.isNotEmpty) {
      context.push('/chats/room', extra: {'sessionId': existing.first.id});
      return;
    }
    try {
      final session = await ref
          .read(sessionsApiProvider)
          .startChatWithStudent(sessions.first.aspirantId);
      ref.invalidate(sessionsListProvider);
      if (!context.mounted) return;
      context.push('/chats/room', extra: {'sessionId': session.id});
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, 'Could not open chat: $e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = sessions.first;
    final latest = sessions.reduce(
      (a, b) => a.requestedAt.compareTo(b.requestedAt) >= 0 ? a : b,
    );
    final activeSessions =
        sessions.where((s) => _isActiveStatus(s.status)).toList()
          ..sort((a, b) => a.requestedAt.compareTo(b.requestedAt));
    final primaryCall = _pickPrimaryCall(activeSessions);
    final aspirantName = first.aspirantName;
    final sub = _rowSubtitle(latest, viewerIsMentor: true);
    final unreadCount = _groupUnreadCount(sessions);

    void openHistory() => showMentorSessionHistory(
      context,
      mentorId: first.aspirantId,
      mentorName: aspirantName,
      sessions: sessions,
      isMentor: true,
    );

    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: openHistory,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          child: Row(
            children: [
              AppAvatar(
                name: aspirantName,
                avatarUrl: first.aspirantAvatarUrl,
                size: 46,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      aspirantName,
                      style: const TextStyle(
                        fontWeight: AppFont.bold,
                        fontSize: AppFont.md,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Empty on the mentor side unless there's a chat-message
                    // preview (status text was dropped here per request).
                    if (sub.text.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      _SubtitleRow(sub: sub, unread: unreadCount > 0),
                    ],
                    // Call actions sit under the name (they wrap) rather
                    // than beside the chat icon, where a confirmed call's
                    // wide status chip + Reschedule + Join pushed off-screen.
                    if (primaryCall != null) ...[
                      const SizedBox(height: 6),
                      _SessionActions(
                        session: primaryCall,
                        isMentor: true,
                        dense: true,
                        showLabel: false,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _RowIconButton(
                icon: Icons.chat_bubble_rounded,
                tooltip: 'Chat with $aspirantName',
                filled: true,
                badgeCount: unreadCount,
                onTap: () => _openChat(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SupportChatEntry extends StatelessWidget {
  const _SupportChatEntry({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: AppCard(
        onTap: onTap,
        gradient: AppGradients.brand,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.support_agent_rounded,
                color: Colors.white,
                size: 19,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Need help?',
                    style: TextStyle(
                      fontSize: AppFont.sm,
                      fontWeight: AppFont.bold,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 1),
                  Text(
                    'Chat with the Uniscope support team',
                    style: TextStyle(
                      fontSize: AppFont.xs,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white70,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

/// A single actionable/completed session, shown as its own card.
class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session, required this.isMentor});
  final Session session;
  final bool isMentor;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SessionHeader(session: session, isMentor: isMentor),
          const SizedBox(height: AppSpacing.md),
          _SessionActions(session: session, isMentor: isMentor),
        ],
      ),
    );
  }
}

/// One row per mentor relationship, aspirant Sessions tab only (see
/// `_groupAllSessionsByCounterpart`'s doc comment for why this consolidates
/// every session with that mentor instead of listing each one).
///
/// Deliberately a flat, single-line list tile — WhatsApp-style — not a card
/// with stacked action rows: name + one status subtitle, then a call icon
/// and a chat icon at the trailing edge. No per-session Join/Cancel/history
/// piles up here anymore — that all lives inside the mentor's own chat
/// screen now (SessionChatScreen: the history action + the scoped
/// ActiveSessionDock for a live/pending call). Tapping the avatar opens the
/// mentor's profile (`/mentors/:id`); tapping anywhere else on the row, or
/// the chat icon, opens the chat thread; the call icon opens the
/// "Request a call" sheet (balance-gated, same as in-chat).
class _AspirantMentorRow extends ConsumerWidget {
  const _AspirantMentorRow({required this.sessions, this.peerChat = false});
  final List<Session> sessions;

  /// True when the viewer is a MENTOR who started this chat with another
  /// mentor (Mentors tab). Same row, but with no call icon — mentors can't
  /// book or pay for calls, so it is chat only.
  final bool peerChat;

  /// Opens the chat with this mentor. Reuses the existing CHAT thread in the
  /// relationship if there is one (mirrors `_MentorStudentRow._openChat`) —
  /// this row is only ever shown because a real session already exists, so
  /// there's no reason to ask the backend to create-or-find one first. That
  /// matters specifically when the mentor's account has since been deleted:
  /// `startChatWithMentor`'s `POST /sessions` does a live mentor lookup and
  /// 404s, surfacing a raw "Mentor 'id' not found" DioException — going
  /// straight to the already-known session id sidesteps that lookup
  /// entirely, since chat history stays readable for an erased account.
  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    final existing =
        sessions
            .where(
              (s) =>
                  s.type == 'CHAT' &&
                  (s.status == SessionStatus.accepted ||
                      s.status == SessionStatus.inProgress ||
                      s.status == SessionStatus.completed),
            )
            .toList()
          ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
    if (existing.isNotEmpty) {
      context.push('/chats/room', extra: {'sessionId': existing.first.id});
      return;
    }
    await startChatWithMentor(context, ref, sessions.first.mentorId);
  }

  Future<void> _requestCall(
    BuildContext context,
    WidgetRef ref,
    String mentorId,
    String mentorName,
    List<String> mentorWindows,
  ) async {
    final wallet = await ref.read(walletBalanceProvider.future);
    if (!context.mounted) return;
    if (wallet.availableUniminutes < _minCallSlotUniminutes) {
      await showLowBalanceSheet(
        context,
        balanceUniminutes: wallet.availableUniminutes,
        reservedUniminutes: wallet.reservedUniminutes,
      );
      return;
    }
    if (!context.mounted) return;
    await showCallRequestSheet(
      context,
      ref,
      mentorId: mentorId,
      mentorName: mentorName,
      mentorWindows: mentorWindows,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = sessions.first;
    final latest = sessions.reduce(
      (a, b) => a.requestedAt.compareTo(b.requestedAt) >= 0 ? a : b,
    );
    final mentorId = first.mentorId;
    final mentorName = first.mentorName;
    final sub = _rowSubtitle(latest, viewerIsMentor: false);
    final unreadCount = _groupUnreadCount(sessions);

    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: () => _openChat(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          child: Row(
            children: [
              GestureDetector(
                // The official Uniscope account has no mentor profile page.
                onTap: first.mentorIsOfficial
                    ? null
                    : () => context.push('/mentors/$mentorId'),
                child: AppAvatar(
                  name: mentorName,
                  avatarUrl: first.mentorAvatarUrl,
                  size: 46,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            mentorName,
                            style: const TextStyle(
                              fontWeight: AppFont.bold,
                              fontSize: AppFont.md,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // The official Uniscope account is marked so it can't
                        // be mistaken for a look-alike name.
                        if (first.mentorIsOfficial) ...[
                          const SizedBox(width: 4),
                          const OfficialBadge(),
                        ],
                      ],
                    ),
                    // Only a chat-message preview ever shows here now —
                    // name-only otherwise (status line dropped per request).
                    if (sub.text.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      _SubtitleRow(sub: sub, unread: unreadCount > 0),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              // Green only when this mentor can actually be booked for a
              // call right now (verified + "accepting call bookings" on,
              // not stale — the backend's `mentorIsAvailable` runs the same
              // `isCallAvailable()` gate every other surface uses). Greyed
              // otherwise, same glyph — a request would just be rejected
              // server-side.
              // No call icon at all for a chat a mentor started with another
              // mentor (peerChat), or a chat the official Uniscope account
              // started with you: chat only.
              if (!peerChat && !first.mentorIsOfficial)
                _RowIconButton(
                  icon: Icons.call_outlined,
                  tooltip: first.mentorIsAvailable
                      ? 'Request a call'
                      : 'Not accepting calls right now',
                  color: first.mentorIsAvailable
                      ? AppColors.primary
                      : AppColors.textMuted,
                  // Tappable only when the mentor is actually bookable —
                  // greyed + disabled otherwise (a request would just 409
                  // server-side).
                  onTap: first.mentorIsAvailable
                      ? () => _requestCall(
                          context,
                          ref,
                          mentorId,
                          mentorName,
                          first.mentorAvailableDays,
                        )
                      : null,
                ),
              _RowIconButton(
                icon: Icons.chat_bubble_rounded,
                tooltip: 'Open chat',
                filled: true,
                badgeCount: unreadCount,
                onTap: () => _openChat(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact trailing action for an aspirant Sessions row. Outlined by
/// default (the call action); [filled] gives the primary-green disc used
/// for the chat action, so "open the conversation" is the row's clear
/// default move.
class _RowIconButton extends StatelessWidget {
  const _RowIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color = AppColors.primary,
    this.filled = false,
    this.badgeCount = 0,
  });

  final IconData icon;

  /// null → the button renders disabled (greyed, not tappable).
  final VoidCallback? onTap;
  final String? tooltip;
  final Color color;
  final bool filled;

  /// Unread-message count shown as a small red badge on the button's
  /// corner. 0 → no badge.
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    if (filled) {
      final button = Material(
        color: AppColors.primary,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      );
      final withBadge = badgeCount <= 0
          ? button
          : Stack(
              clipBehavior: Clip.none,
              children: [
                button,
                Positioned(
                  top: -3,
                  right: -3,
                  child: UnreadBadge(count: badgeCount),
                ),
              ],
            );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: tooltip != null
            ? Tooltip(message: tooltip!, child: withBadge)
            : withBadge,
      );
    }
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 21),
      color: color,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
    );
  }
}

/// Every past chat/call with one mentor, newest first — reuses the same
/// `_SessionCard` rendering (cost, duration, review prompt, everything) the
/// Sessions tab used to show inline for every session; now reached from
/// either the Sessions tab's collapsed mentor row or directly from that
/// mentor's own chat screen (see SessionChatScreen's history action),
/// which is the actual "moved inside the mentor's chat" destination for
/// this history per the product decision behind
/// `_groupAllSessionsByCounterpart`.
/// Past *calls* with one counterpart, newest first. Originally
/// aspirant-only (viewing history with a mentor, from `SessionChatScreen`'s
/// history action); generalized 2026-09-07 with an `isMentor` flag so the
/// mentor Sessions tab's per-student row (`_MentorStudentRow`) can reuse the
/// exact same sheet for "history with this student" instead of duplicating
/// it — the name stays `showMentorSessionHistory` (about the mentor's own
/// history, not who's viewing it) so the existing aspirant call site needs
/// no change.
///
/// CHAT sessions are excluded (2026-09-08, per request): a chat is one
/// continuous thread you're already looking at, so a "chat session" card
/// with an "Open Chat" button here is redundant. This sheet is a record of
/// calls only.
Future<void> showMentorSessionHistory(
  BuildContext context, {
  required String mentorId,
  required String mentorName,
  required List<Session> sessions,
  bool isMentor = false,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'History with $mentorName',
                    style: const TextStyle(
                      fontSize: AppFont.lg,
                      fontWeight: AppFont.extraBold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            // Was a plain list captured once when the sheet opened — an
            // accept/confirm-time action taken from inside this sheet
            // (_SessionActions below) invalidates sessionsListProvider, but
            // that invalidation never reached this already-open sheet's
            // static snapshot, so the card kept showing its pre-accept
            // state ("Confirm a time") and a second tap re-sent an already-
            // accepted session's accept request, surfacing the backend's
            // "Cannot accept a session in status ACCEPTED" as a raw error
            // (device report). Now watches the live list directly, falling
            // back to the snapshot passed in only while that watch hasn't
            // resolved yet, so the sheet reflects the real session state the
            // instant an action inside it completes.
            child: Consumer(
              builder: (context, ref, _) {
                final live = ref
                    .watch(sessionsListProvider)
                    .maybeWhen(data: (all) => all, orElse: () => sessions);
                final counterpart = live.where(
                  (s) => isMentor
                      ? s.aspirantId == mentorId
                      : s.mentorId == mentorId,
                );
                final sorted =
                    counterpart.where((s) => s.type == 'AUDIO_CALL').toList()
                      ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
                return sorted.isEmpty
                    ? const EmptyState(
                        icon: Icons.call_rounded,
                        title: 'No calls yet',
                        message:
                            'Past audio calls with this person will show up here.',
                      )
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        itemCount: sorted.length,
                        itemBuilder: (_, i) => _SessionCard(
                          session: sorted[i],
                          isMentor: isMentor,
                        ),
                      );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _SessionHeader extends StatelessWidget {
  const _SessionHeader({required this.session, required this.isMentor});
  final Session session;
  final bool isMentor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AppAvatar(
          name: isMentor ? session.aspirantName : session.mentorName,
          avatarUrl: isMentor
              ? session.aspirantAvatarUrl
              : session.mentorAvatarUrl,
          size: 40,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            isMentor ? session.aspirantName : session.mentorName,
            style: const TextStyle(
              fontWeight: AppFont.bold,
              fontSize: AppFont.md,
            ),
          ),
        ),
      ],
    );
  }
}

/// Type label, status chip, action buttons, and review prompt for one
/// session — reused standalone (_SessionCard) and stacked (_MergedSessionCard).
/// `SessionsApi.accept`/`.reschedule` rethrow the backend's own message as
/// `Exception("...")` (see sessions_api.dart's _dioMessage) — strip the
/// wrapper so the snackbar shows e.g. "confirmedFor must be a 30-minute
/// slot" instead of "Exception: confirmedFor must be a 30-minute slot".
/// Anything else (a raw DioException from `cancel`/`reject`, which don't do
/// this rethrow) passes through unchanged, same as before this existed.
String _friendlyActionError(Object e) {
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring('Exception: '.length) : s;
}

class _SessionActions extends ConsumerStatefulWidget {
  const _SessionActions({
    required this.session,
    required this.isMentor,
    this.dense = false,
    this.showLabel = true,
  });
  final Session session;
  final bool isMentor;

  /// Compact layout used inside a merged card: small icon-only buttons for
  /// Open Chat / Join Call instead of full-width labelled pills, so two
  /// stacked sessions don't blow up the card's height.
  final bool dense;

  /// False when the type/status row is shown elsewhere (e.g. inline in the
  /// card header next to the name) — renders just the action controls.
  final bool showLabel;

  @override
  ConsumerState<_SessionActions> createState() => _SessionActionsState();
}

class _SessionActionsState extends ConsumerState<_SessionActions> {
  bool _busy = false;

  Future<void> _act(Future<Session> Function(String) action) async {
    setState(() => _busy = true);
    try {
      await action(widget.session.id);
      ref.invalidate(sessionsListProvider);
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, 'Failed: ${_friendlyActionError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelWithDeflection(SessionsApi api) async {
    setState(() => _busy = true);
    try {
      await api.cancel(widget.session.id);
      ref.invalidate(sessionsListProvider);
      if (!mounted) return;
      await showCancelDeflectionSheet(
        context,
        ref,
        excludeMentorId: widget.session.mentorId,
      );
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Mentor backing out of a call they've already accepted — unlike the
  /// aspirant's withdraw-a-request cancel, this drops a booking the student
  /// is expecting, so it gets a confirm step (no deflection sheet — that's
  /// aspirant-only retention UX for finding another mentor).
  Future<void> _cancelBooking(SessionsApi api) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this call?'),
        content: const Text(
          "The student will be notified and can rebook whenever they're "
          'ready.\n\n'
          'Note: Repeated cancellations after confirming a time slot may '
          'lead to account review.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep booking'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel call'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _act(api.cancel);
  }

  /// Either party moving an already-confirmed call to a new time
  /// (2026-09-13). Reuses the exact same day-and-slot picker the aspirant
  /// used to request the call and the mentor uses for "Suggest another
  /// time" at Accept (`CustomCallTimeScreen`), so a reschedule picks a time
  /// the same way as everywhere else in the booking flow. Deliberately no
  /// confirm dialog before the picker (picking a time IS the commitment,
  /// same as the original booking) — the backend's 409 on a real
  /// double-booking clash surfaces via `_act`'s own error snackbar.
  Future<void> _rescheduleBooking(SessionsApi api) async {
    final picked = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute(builder: (_) => const CustomCallTimeScreen()),
    );
    if (picked == null || !mounted) return;
    await _act((id) => api.reschedule(id, picked));
  }

  /// A mentor accepting an audio call is already in the app right now — no
  /// need to wait on a push round-trip to get THEM onto the call screen
  /// (the aspirant still needs the push deep-link in push_service.dart,
  /// since they're not the one who just tapped Accept). Without this, both
  /// sides only reach /call/:sessionId by each separately remembering to
  /// tap "Join Call" later, which is why calls were getting stuck on the
  /// ringing screen for both parties — see CallScreen's dual-confirm join.
  Future<void> _acceptAndMaybeJoin(SessionsApi api) async {
    final session = widget.session;
    final scheduled =
        session.type == 'AUDIO_CALL' && session.requestedFor != null;

    // A scheduled request: the mentor picks the concrete 30-min slot first.
    DateTime? confirmedFor;
    if (scheduled) {
      confirmedFor = await showConfirmCallTimeSheet(
        context,
        session: session,
        busy: mentorBusyIntervals(
          ref.read(sessionsListProvider).asData?.value ?? const [],
          excludeSessionId: session.id,
        ),
      );
      if (confirmedFor == null || !mounted) return; // backed out
    }

    setState(() => _busy = true);
    try {
      final updated = await api.accept(session.id, confirmedFor: confirmedFor);
      ref.invalidate(sessionsListProvider);
      if (!mounted) return;
      if (updated.type == 'AUDIO_CALL' && confirmedFor == null) {
        // Instant — drop straight into the call. A scheduled call connects
        // at its slot, not now.
        CallOverlayController.instance.open(updated.id);
      } else if (confirmedFor != null) {
        showAppSnackBar(
          context,
          'Confirmed for ${friendlyCallTime(confirmedFor)}',
        );
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, 'Failed: ${_friendlyActionError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final api = ref.read(sessionsApiProvider);
    final isCall = session.type == 'AUDIO_CALL';
    final statusView = sessionStatusView(session, isMentor: widget.isMentor);
    final canOpenChat =
        session.type == 'CHAT' &&
        (session.status == SessionStatus.accepted ||
            session.status == SessionStatus.inProgress ||
            session.status == SessionStatus.completed);
    final canJoinCall =
        isCall &&
        (session.status == SessionStatus.accepted ||
            session.status == SessionStatus.ringing ||
            session.status == SessionStatus.inProgress);
    final canReview =
        !widget.isMentor && session.status == SessionStatus.completed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showLabel) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  isCall && session.callSlotMinutes != null
                      ? 'Audio call · ${uniminutesLabel(slotUniminutes(session.callSlotMinutes!))}'
                      : 'Chat',
                  style: const TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              // Chat has no approval gate — anyone can message anyone for
              // free, so a PENDING/ACCEPTED chip on a chat row is just
              // noise. Only calls have a real status worth surfacing.
              if (isCall)
                StatusChip(label: statusView.label, color: statusView.color),
            ],
          ),
          if (isCall && session.requestedFor != null) ...[
            SizedBox(height: widget.dense ? 2 : AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 12,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    session.requestedForAlt != null
                        ? 'Requested for ${friendlyCallTime(session.requestedFor!)} '
                              'or ${friendlyCallTime(session.requestedForAlt!)}'
                        : 'Requested for ${friendlyCallTime(session.requestedFor!)}',
                    style: const TextStyle(
                      fontSize: AppFont.xs,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (isCall &&
              widget.isMentor &&
              session.status == SessionStatus.pending) ...[
            // Instant request (no requestedFor). The mentor needs to know
            // Accept isn't a "confirm for later" — it drops straight into
            // the call.
            SizedBox(height: widget.dense ? 2 : AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.bolt_rounded,
                  size: 12,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 4),
                const Flexible(
                  child: Text(
                    'Instant request — Accept connects the call now. '
                    'Make sure you can talk.',
                    style: TextStyle(
                      fontSize: AppFont.xs,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: widget.dense ? AppSpacing.xs : AppSpacing.sm),
        ],
        _ActionsLayout(
          dense: widget.dense,
          stretch: widget.showLabel,
          children: [
            if (widget.isMentor && session.status == SessionStatus.pending) ...[
              _ActionButton(
                label: 'Reject',
                outlined: true,
                dense: widget.dense,
                onPressed: _busy ? null : () => _act(api.reject),
              ),
              const _Gap(),
              _ActionButton(
                label: !isCall
                    ? 'Accept'
                    : session.requestedFor == null
                    ? 'Accept & join'
                    : 'Confirm a time',
                dense: widget.dense,
                busy: _busy,
                onPressed: _busy ? null : () => _acceptAndMaybeJoin(api),
              ),
            ] else if (!widget.isMentor &&
                // Only AUDIO_CALL still has a "withdraw my request" phase —
                // CHAT sessions open immediately and skip PENDING/ACCEPTED
                // entirely, so there's never an outstanding chat request to
                // cancel.
                isCall &&
                (session.status == SessionStatus.pending ||
                    session.status == SessionStatus.accepted)) ...[
              widget.dense
                  ? _TappableStatusChip(
                      label: statusView.label,
                      color: statusView.color,
                      onTap: _busy ? null : () => _cancelWithDeflection(api),
                    )
                  : _ActionButton(
                      label: 'Cancel',
                      outlined: true,
                      onPressed: _busy
                          ? null
                          : () => _cancelWithDeflection(api),
                    ),
              // Reschedule: only for a confirmed (ACCEPTED) call with a real
              // agreed time — an Instant request has nothing to move, and a
              // still-PENDING one is withdrawn (Cancel), not rescheduled.
              if (session.status == SessionStatus.accepted &&
                  session.confirmedFor != null) ...[
                const _Gap(),
                widget.dense
                    ? _CompactIconAction(
                        icon: Icons.event_repeat_rounded,
                        tooltip: 'Reschedule',
                        onPressed: () {
                          if (!_busy) _rescheduleBooking(api);
                        },
                      )
                    : _ActionButton(
                        label: 'Reschedule',
                        outlined: true,
                        onPressed: _busy ? null : () => _rescheduleBooking(api),
                      ),
              ],
            ] else if (widget.isMentor &&
                // A mentor's response to a still-PENDING request is
                // accept/reject (handled above), not cancel — this only
                // covers backing out of a booking they've already accepted
                // and now can't make.
                isCall &&
                session.status == SessionStatus.accepted) ...[
              widget.dense
                  ? _TappableStatusChip(
                      label: statusView.label,
                      color: statusView.color,
                      onTap: _busy ? null : () => _cancelBooking(api),
                    )
                  : _ActionButton(
                      label: 'Cancel',
                      outlined: true,
                      onPressed: _busy ? null : () => _cancelBooking(api),
                    ),
              // See the aspirant-side Reschedule note above — same
              // condition, same "move it directly, other party notified"
              // action, either party can initiate.
              if (session.confirmedFor != null) ...[
                const _Gap(),
                widget.dense
                    ? _CompactIconAction(
                        icon: Icons.event_repeat_rounded,
                        tooltip: 'Reschedule',
                        onPressed: () {
                          if (!_busy) _rescheduleBooking(api);
                        },
                      )
                    : _ActionButton(
                        label: 'Reschedule',
                        outlined: true,
                        onPressed: _busy ? null : () => _rescheduleBooking(api),
                      ),
              ],
            ],
            if (canOpenChat) ...[
              const _Gap(),
              widget.dense
                  ? _CompactIconAction(
                      icon: Icons.forum_rounded,
                      tooltip: 'Open Chat',
                      onPressed: () => context.push(
                        '/chats/room',
                        extra: {'sessionId': session.id},
                      ),
                    )
                  : Expanded(
                      child: FilledButton.icon(
                        onPressed: () => context.push(
                          '/chats/room',
                          extra: {'sessionId': session.id},
                        ),
                        icon: const Icon(Icons.forum_rounded, size: 17),
                        label: const Text('Open Chat'),
                      ),
                    ),
            ],
            if (canJoinCall) ...[
              const _Gap(),
              Builder(
                builder: (context) {
                  final joinableNow = isScheduledCallJoinableNow(
                    session.confirmedFor,
                    alreadyLive: session.status == SessionStatus.inProgress,
                  );
                  void onJoin() {
                    if (!joinableNow) {
                      showAppSnackBar(
                        context,
                        'This call is scheduled for '
                        '${friendlyCallTime(session.confirmedFor!)}. '
                        'You can join $kCallEarlyJoinWindowMinutes minutes before.',
                      );
                      return;
                    }
                    CallOverlayController.instance.open(session.id);
                  }

                  final label = joinableNow
                      ? 'Join Call'
                      : friendlyCallTime(session.confirmedFor!);
                  return widget.dense
                      ? _CompactIconAction(
                          icon: joinableNow
                              ? Icons.call_rounded
                              : Icons.schedule_rounded,
                          tooltip: joinableNow ? 'Join Call' : label,
                          onPressed: onJoin,
                        )
                      : Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: joinableNow
                                  ? AppColors.primary
                                  : AppColors.textMuted,
                            ),
                            onPressed: onJoin,
                            icon: Icon(
                              joinableNow
                                  ? Icons.call_rounded
                                  : Icons.schedule_rounded,
                              size: 17,
                            ),
                            label: Text(label),
                          ),
                        );
                },
              ),
            ],
          ],
        ),
        if (canReview) _ReviewPrompt(session: session),
      ],
    );
  }
}

/// Spacer between action buttons. A dedicated type (not a bare SizedBox) so
/// [_ActionsLayout] can drop it in wrap mode, where `Wrap.spacing` does the job.
class _Gap extends StatelessWidget {
  const _Gap();
  @override
  Widget build(BuildContext context) => const SizedBox(width: AppSpacing.sm);
}

/// Lays out a session's action buttons. Full-width rows (the labelled card)
/// stay a plain [Row]; the [dense] list-row variant wraps onto a second line
/// instead, because "Confirmed for Tomorrow, 12:00 PM ×" + Reschedule + Join
/// is wider than the space a Sessions list row has left after the avatar,
/// name and chat icon — as a single Row it overflowed off-screen and crushed
/// the person's name to nothing.
class _ActionsLayout extends StatelessWidget {
  const _ActionsLayout({
    required this.dense,
    required this.stretch,
    required this.children,
  });

  final bool dense;
  final bool stretch;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!dense) {
      return Row(
        mainAxisSize: stretch ? MainAxisSize.max : MainAxisSize.min,
        children: children,
      );
    }
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children.where((c) => c is! _Gap).toList(),
    );
  }
}

/// Reject/Accept/Cancel — full-width when standalone, content-sized when
/// [dense] (stacked inside a merged card).
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onPressed,
    this.outlined = false,
    this.dense = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  final bool dense;
  final bool busy;

  static final _denseOutlinedStyle = OutlinedButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: const TextStyle(
      fontSize: AppFont.xs,
      fontWeight: AppFont.semibold,
    ),
  );

  static final _denseFilledStyle = FilledButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: const TextStyle(fontSize: AppFont.xs, fontWeight: AppFont.bold),
  );

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Text(label);

    final button = outlined
        ? OutlinedButton(
            onPressed: onPressed,
            style: dense ? _denseOutlinedStyle : null,
            child: child,
          )
        : FilledButton(
            onPressed: onPressed,
            style: dense ? _denseFilledStyle : null,
            child: child,
          );

    return dense ? button : Expanded(child: button);
  }
}

/// Icon-only round button used for Open Chat / Join Call inside a merged
/// card, instead of a full-width labelled pill.
class _CompactIconAction extends StatelessWidget {
  const _CompactIconAction({
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: AppColors.primary,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 17, color: Colors.white),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: button) : button;
  }
}

/// A call's status (PENDING/ACCEPTED/…), doubling as the cancel control in
/// the merged card — tapping it withdraws the request, so a separate
/// "Cancel" button isn't needed alongside it.
class _TappableStatusChip extends StatelessWidget {
  const _TappableStatusChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Tap to cancel',
      child: Material(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.full),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: AppFont.bold,
                    letterSpacing: 0.3,
                    color: color,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(Icons.close_rounded, size: 12, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewPrompt extends ConsumerWidget {
  const _ReviewPrompt({required this.session});
  final Session session;

  Future<void> _openReviewSheet(BuildContext context, WidgetRef ref) async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => RateMentorSheet(sessionId: session.id),
    );
    if (submitted == true) {
      ref.invalidate(hasReviewedProvider(session.id));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewedAsync = ref.watch(hasReviewedProvider(session.id));

    return reviewedAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (reviewed) {
        if (reviewed) {
          return const Padding(
            padding: EdgeInsets.only(top: AppSpacing.sm),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 15,
                  color: AppColors.primary,
                ),
                SizedBox(width: 4),
                Text(
                  'You reviewed this session',
                  style: TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _openReviewSheet(context, ref),
              icon: const Icon(Icons.star_outline_rounded, size: 17),
              label: const Text('Leave a review'),
            ),
          ),
        );
      },
    );
  }
}

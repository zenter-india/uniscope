import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'reaction_badge.dart';
import 'reactions_sheet.dart';
import 'scope_post.dart';

/// The Uniscope signature: a magnifying "scope" lens, echoing the logo. It is
/// drawn faintly behind every post and is what makes an exported post
/// recognisably ours.
class LensPainter extends CustomPainter {
  const LensPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * 0.30;
    final c = Offset(size.width - r * 0.45, size.height - r * 0.40);
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.22
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, ring);
    const dir = Offset(0.7071, 0.7071);
    canvas.drawLine(c + dir * (r + r * 0.12), c + dir * (r * 1.9), ring);
    // A small glint inside the lens.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.62),
      3.45,
      0.95,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.09
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(LensPainter old) => old.color != color;
}

/// A tiny lens used as the Uniscope mark next to the wordmark.
class MiniLens extends StatelessWidget {
  const MiniLens({super.key, required this.color, this.size = 14});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MiniLensPainter(color));
}

class _MiniLensPainter extends CustomPainter {
  const _MiniLensPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.14
      ..strokeCap = StrokeCap.round;
    final r = size.width * 0.32;
    final c = Offset(size.width * 0.40, size.height * 0.40);
    canvas.drawCircle(c, r, p);
    canvas.drawLine(
      c + const Offset(0.7071, 0.7071) * (r + 1),
      Offset(size.width * 0.92, size.height * 0.92),
      p,
    );
  }

  @override
  bool shouldRepaint(_MiniLensPainter old) => old.color != color;
}

/// How each kind of post looks, so the feed can be read at a glance: its own
/// accent colour (icon tile, label, card edge) and its own shape. The author's
/// chosen theme still colours the canvas itself.
extension PostTypeLook on PostType {
  Color get accent => switch (this) {
    PostType.insight => const Color(0xFFBA7517),
    PostType.ask => const Color(0xFF0F6E56),
    PostType.tip => const Color(0xFFD85A30),
    PostType.story => const Color(0xFF534AB7),
    PostType.poll => const Color(0xFF185FA5),
  };

  /// Ask has one sharp corner like a speech bubble, a tip is a compact pill,
  /// the rest are soft cards.
  BorderRadius get canvasRadius => switch (this) {
    PostType.ask => const BorderRadius.only(
      topLeft: Radius.circular(28),
      topRight: Radius.circular(28),
      bottomRight: Radius.circular(28),
      bottomLeft: Radius.circular(6),
    ),
    PostType.tip => BorderRadius.circular(34),
    PostType.insight => const BorderRadius.only(
      topLeft: Radius.circular(8),
      topRight: Radius.circular(26),
      bottomRight: Radius.circular(26),
      bottomLeft: Radius.circular(26),
    ),
    _ => BorderRadius.circular(26),
  };

  double get canvasMinHeight => switch (this) {
    PostType.tip => 0,
    PostType.ask => 168,
    PostType.poll => 150,
    _ => 200,
  };
}

/// The themed canvas of a post. The composer reuses it with a text field as
/// [body], so what you type is what the post will look like.
class ScopeCanvas extends StatelessWidget {
  const ScopeCanvas({
    super.key,
    required this.theme,
    required this.type,
    required this.author,
    required this.body,
    this.minHeight,
    this.trailing,
  });

  final ScopeTheme theme;
  final PostType type;
  final String author;
  final Widget body;

  /// Defaults to the post type's own height (a tip is compact).
  final double? minHeight;

  /// Shown at the right of the footer (the composer puts the counter here).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ink = theme.ink;
    final compact = type == PostType.tip;
    return ClipRRect(
      borderRadius: type.canvasRadius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: theme.colors,
          ),
        ),
        child: CustomPaint(
          painter: LensPainter(ink.withValues(alpha: theme.dark ? 0.12 : 0.08)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minHeight ?? type.canvasMinHeight,
            ),
            child: Padding(
              padding: compact
                  ? const EdgeInsets.fromLTRB(20, 14, 20, 12)
                  : const EdgeInsets.fromLTRB(22, 18, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // The type's own coloured tile, then its name.
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: type.accent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 1.2,
                            ),
                          ),
                          child: Icon(type.icon, size: 15, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          type.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.3,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compact ? 10 : 16),
                  body,
                  SizedBox(height: compact ? 12 : 20),
                  Row(
                    children: [
                      MiniLens(color: ink.withValues(alpha: 0.75)),
                      const SizedBox(width: 6),
                      Text(
                        'uniscope',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: ink.withValues(alpha: 0.75),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '  ·  $author',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: ink.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle scopeTextStyle(
  ScopeTheme theme,
  PostSize size,
  bool bold, {
  PostType? type,
}) => TextStyle(
  fontSize: size.fontSize,
  height: 1.3,
  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
  // A story reads like a personal note.
  fontStyle: type == PostType.story ? FontStyle.italic : FontStyle.normal,
  color: theme.ink,
);

/// A post as the feed shows it: who wrote it, the styled card, then reactions,
/// comments, save and share.
class ScopePostCard extends StatelessWidget {
  const ScopePostCard({
    super.key,
    required this.post,
    required this.onReact,
    required this.onSave,
    required this.onShare,
    required this.onComments,
    this.onVote,
    this.onEdit,
    this.onDelete,
    this.onReport,
    this.onOpenAuthor,
    this.onChatAuthor,
    this.talkLabel,
    this.onTalk,
  });

  /// "Talk to Asha · 6 Uniminutes": shown under a mentor's post when they are
  /// taking call bookings (null hides it). [onTalk] opens the call request.
  final String? talkLabel;
  final VoidCallback? onTalk;

  final ScopePost post;

  /// The viewer's new reaction (null takes it back).
  final void Function(Reaction? reaction) onReact;
  final VoidCallback onSave;
  final VoidCallback onShare;
  final VoidCallback onComments;

  /// Called with the option id when the viewer taps a poll option.
  final void Function(String optionId)? onVote;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  /// Open the author's profile (a mentor's page), and start a chat with them.
  final VoidCallback? onOpenAuthor;
  final VoidCallback? onChatAuthor;

  (Color, Color) get _roleColors => switch (post.author.role) {
    'MENTOR' => (AppColors.primaryLight, AppColors.primaryDark),
    'ASPIRANT' => (const Color(0xFFEDE7FF), const Color(0xFF4A3F9A)),
    _ => (AppColors.logoNavy, Colors.white),
  };

  @override
  Widget build(BuildContext context) {
    final theme = post.scopeTheme;
    final a = post.author;
    final (roleBg, roleFg) = _roleColors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: post.type.accent.withValues(alpha: 0.35)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14102A43),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onOpenAuthor,
                child: AppAvatar(
                  name: a.displayName,
                  size: 42,
                  solid: true,
                  avatarUrl: a.avatarUrl,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: onOpenAuthor,
                            child: Text(
                              a.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        if (a.isMentor && a.isVerified) ...[
                          const SizedBox(width: 3),
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: AppColors.primary,
                          ),
                        ],
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: roleBg,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            a.roleLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: roleFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      [
                        if (a.detail.isNotEmpty) a.detail,
                        timeAgo(post.createdAt),
                        if (post.editedAt != null) 'edited',
                      ].join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(
                  Icons.more_horiz_rounded,
                  color: AppColors.textSecondary,
                ),
                onSelected: (v) => switch (v) {
                  'edit' => onEdit?.call(),
                  'delete' => onDelete?.call(),
                  'profile' => onOpenAuthor?.call(),
                  'chat' => onChatAuthor?.call(),
                  _ => onReport?.call(),
                },
                itemBuilder: (_) => post.mine
                    ? const [
                        PopupMenuItem(value: 'edit', child: Text('Edit post')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete post'),
                        ),
                      ]
                    : [
                        if (onOpenAuthor != null)
                          const PopupMenuItem(
                            value: 'profile',
                            child: Text('View profile'),
                          ),
                        if (onChatAuthor != null)
                          const PopupMenuItem(
                            value: 'chat',
                            child: Text('Chat with mentor'),
                          ),
                        const PopupMenuItem(
                          value: 'report',
                          child: Text('Report post'),
                        ),
                      ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ScopeCanvas(
            theme: theme,
            type: post.type,
            author: a.displayName,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  TextSpan(
                    children: scopeSpans(
                      post.text,
                      scopeTextStyle(
                        theme,
                        post.size,
                        post.bold,
                        type: post.type,
                      ),
                      theme,
                    ),
                  ),
                  textAlign: post.align,
                ),
                if (post.poll != null) ...[
                  const SizedBox(height: 16),
                  PollView(poll: post.poll!, theme: theme, onVote: onVote),
                ],
              ],
            ),
          ),
          if (talkLabel != null && onTalk != null) ...[
            const SizedBox(height: 10),
            Material(
              color: const Color(0xFFE6F3F1),
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onTalk,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.call_rounded,
                        size: 17,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          talkLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      // Tap = Spark (tap again to take it back); press and hold
                      // to pick another reaction.
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _ReactionChip(post: post, onReact: onReact),
                      ),
                      _CountChip(
                        icon: Icons.chat_bubble_outline_rounded,
                        count: post.commentCount,
                        tooltip: 'Comments',
                        onTap: onComments,
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: post.saved ? 'Remove from saved' : 'Save post',
                visualDensity: VisualDensity.compact,
                onPressed: onSave,
                icon: Icon(
                  post.saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: post.saved
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: 'Share',
                visualDensity: VisualDensity.compact,
                onPressed: onShare,
                // A paper plane, like LinkedIn and Instagram: "send this to someone".
                icon: Transform.rotate(
                  angle: -0.45,
                  child: const Icon(
                    Icons.send_outlined,
                    size: 22,
                    color: AppColors.textSecondary,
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

/// The options of a poll, drawn on the post's own theme. Before the viewer
/// votes the options are plain buttons; after voting (or once the poll has
/// ended) each shows its share as a bar, with the viewer's pick ticked.
/// Anyone can peek at the results without voting. Votes are anonymous.
class PollView extends StatefulWidget {
  const PollView({
    super.key,
    required this.poll,
    required this.theme,
    this.onVote,
  });

  final ScopePoll poll;
  final ScopeTheme theme;
  final void Function(String optionId)? onVote;

  @override
  State<PollView> createState() => _PollViewState();
}

class _PollViewState extends State<PollView> {
  bool _peek = false;

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    final ink = widget.theme.ink;
    final showResults = poll.voted || poll.closed || _peek;
    final total = poll.totalVotes;
    final lead = poll.options.fold<int>(0, (m, o) => o.votes > m ? o.votes : m);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final o in poll.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _PollOptionRow(
              text: o.text,
              ink: ink,
              mine: poll.myVote == o.id,
              leading: showResults && lead > 0 && o.votes == lead,
              fraction: showResults && total > 0 ? o.votes / total : 0,
              percent: showResults
                  ? (total == 0 ? 0 : (o.votes * 100 / total).round())
                  : null,
              enabled: !poll.closed && widget.onVote != null,
              onTap: () => widget.onVote?.call(o.id),
            ),
          ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                [
                  total == 1 ? '1 vote' : '$total votes',
                  poll.timeLeft,
                  if (!poll.closed && !poll.voted) 'tap to vote',
                  if (!poll.closed && poll.voted) 'you can change your vote',
                ].join('  ·  '),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ink.withValues(alpha: 0.7),
                ),
              ),
            ),
            if (!showResults)
              GestureDetector(
                onTap: () => setState(() => _peek = true),
                child: Text(
                  'Show results',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: ink,
                    decoration: TextDecoration.underline,
                    decorationColor: ink.withValues(alpha: 0.5),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PollOptionRow extends StatelessWidget {
  const _PollOptionRow({
    required this.text,
    required this.ink,
    required this.mine,
    required this.leading,
    required this.fraction,
    required this.percent,
    required this.enabled,
    required this.onTap,
  });

  final String text;
  final Color ink;
  final bool mine;

  /// The option with the most votes (shown bolder).
  final bool leading;
  final double fraction;

  /// Null while results are hidden.
  final int? percent;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Semantics(
      button: enabled,
      selected: mine,
      label: percent == null ? text : '$text, $percent percent',
      child: InkWell(
        borderRadius: radius,
        onTap: enabled ? onTap : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.10),
            borderRadius: radius,
            border: Border.all(
              color: ink.withValues(alpha: mine ? 0.9 : 0.25),
              width: mine ? 2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (percent != null)
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (_, c) => Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOutCubic,
                          width: c.maxWidth * fraction,
                          color: ink.withValues(alpha: leading ? 0.28 : 0.16),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      if (mine) ...[
                        Icon(Icons.check_circle_rounded, size: 18, color: ink),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          text,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.2,
                            fontWeight: (mine || leading)
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: ink,
                          ),
                        ),
                      ),
                      if (percent != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '$percent%',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.icon,
    required this.count,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final int count;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The reaction button (icon only). Tapping it (or pressing and holding, or
/// right-clicking) opens the picker; choosing your current reaction again
/// takes it back. Once reacted it shows the viewer's own icon, which pops with
/// a ring of sparks the moment it is chosen. Beside it, when anyone has
/// reacted, the most used icons and the total; tapping those opens the list of
/// who reacted and with what.
class _ReactionChip extends StatefulWidget {
  const _ReactionChip({required this.post, required this.onReact});

  final ScopePost post;
  final void Function(Reaction? reaction) onReact;

  @override
  State<_ReactionChip> createState() => _ReactionChipState();
}

class _ReactionChipState extends State<_ReactionChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didUpdateWidget(_ReactionChip old) {
    super.didUpdateWidget(old);
    final was = old.post.myReaction?.shown;
    final now = widget.post.myReaction?.shown;
    // A new reaction (not taking one back): play the pop.
    if (now != null && now != was) _burst.forward(from: 0);
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  Future<void> _pick(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final mine = widget.post.myReaction?.shown;
    final chosen = await showReactionPicker(
      context,
      box.localToGlobal(Offset.zero) & box.size,
      current: mine,
    );
    if (chosen == null) return;
    widget.onReact(chosen == mine ? null : chosen);
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final mine = post.myReaction?.shown;
    final total = post.totalReactions;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Builder(
          builder: (ctx) => Semantics(
            button: true,
            label: mine == null
                ? 'React'
                : 'Your reaction: ${mine.label}. Tap to change',
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => _pick(ctx),
              onLongPress: () => _pick(ctx),
              onSecondaryTap: () => _pick(ctx),
              child: SizedBox(
                width: 44,
                height: 36,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          color: mine?.tint ?? Colors.transparent,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: mine == null
                                ? AppColors.border
                                : mine.color.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _burst,
                          builder: (_, __) => CustomPaint(
                            painter: _BurstPainter(
                              _burst.value,
                              (mine ?? Reaction.helpful).color,
                            ),
                          ),
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _burst,
                      builder: (_, child) {
                        final t = _burst.value;
                        // Swells then settles while the burst plays.
                        final pop = (t <= 0 || t >= 1)
                            ? 1.0
                            : 1 + 0.4 * math.sin(t * math.pi);
                        return Transform.scale(scale: pop, child: child);
                      },
                      child: AnimatedScale(
                        scale: mine != null ? 1.12 : 1,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutBack,
                        child: Opacity(
                          opacity: mine == null ? 0.55 : 1,
                          child: ReactionBadge(
                            mine ?? Reaction.helpful,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (total > 0) ...[
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: () => showReactionsSheet(context, post),
            child: Semantics(
              button: true,
              label: '$total reactions, see who reacted',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ReactionStack(kinds: post.topReactions()),
                    const SizedBox(width: 6),
                    // The total slides up when it changes.
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.5),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: Text(
                        '$total',
                        key: ValueKey(total),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The ring and the little sparks that fly out when a reaction is chosen.
/// [t] runs 0 to 1; nothing is drawn at either end.
class _BurstPainter extends CustomPainter {
  const _BurstPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final c = size.center(Offset.zero);
    final fade = 1 - t;
    canvas.drawCircle(
      c,
      10 + 22 * t,
      Paint()
        ..color = color.withValues(alpha: 0.5 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * fade,
    );
    final dot = Paint()..color = color.withValues(alpha: fade);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + math.pi / 8;
      final r = 12 + 20 * Curves.easeOut.transform(t);
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * r,
        2.8 * fade,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t || old.color != color;
}

/// Overlapping circles holding the icons people used most on the post.
class _ReactionStack extends StatelessWidget {
  const _ReactionStack({required this.kinds});
  final List<Reaction> kinds;

  @override
  Widget build(BuildContext context) {
    const size = 22.0;
    const step = 15.0;
    return SizedBox(
      width: size + (kinds.length - 1) * step,
      height: size,
      child: Stack(
        children: [
          for (var i = kinds.length - 1; i >= 0; i--)
            Positioned(
              left: i * step,
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: ReactionBadge(kinds[i], size: size - 3),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens the reaction picker just above [anchor] (the reaction button) and
/// returns the one chosen, or null if dismissed. Choosing [current] again
/// means "take my reaction back" (the caller decides).
Future<Reaction?> showReactionPicker(
  BuildContext context,
  Rect anchor, {
  Reaction? current,
}) {
  return showGeneralDialog<Reaction>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close reactions',
    barrierColor: const Color(0x1A000000),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (_, __, ___) =>
        _ReactionPicker(anchor: anchor, current: current),
    transitionBuilder: (_, anim, __, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

/// The row of reactions. The icons pop in one after another. Touching,
/// hovering, or sliding a finger across them enlarges the one under the
/// pointer and shows its name above it; letting go (or clicking) chooses it.
class _ReactionPicker extends StatefulWidget {
  const _ReactionPicker({required this.anchor, this.current});
  final Rect anchor;
  final Reaction? current;

  @override
  State<_ReactionPicker> createState() => _ReactionPickerState();
}

class _ReactionPickerState extends State<_ReactionPicker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  )..forward();

  /// Index of the reaction under the pointer, if any.
  int? _hot;

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _setHot(int? i) {
    if (i == _hot) return;
    // A light tick each time the pointer reaches a different reaction.
    if (i != null) HapticFeedback.selectionClick();
    setState(() => _hot = i);
  }

  int? _indexAt(double dx, double itemW) {
    final i = (dx / itemW).floor();
    return i >= 0 && i < kPickerReactions.length ? i : null;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    // Eight items must fit a narrow phone: size them to the screen width
    // (never above 52 px each).
    final itemW = ((screen.width - 48) / kPickerReactions.length)
        .clamp(34.0, 52.0)
        .toDouble();
    final ring = itemW - 4;
    const pad = 10.0;
    const labelH = 38.0;
    final rowW = kPickerReactions.length * itemW;
    final pillW = rowW + pad * 2;
    final pillH = ring + pad * 2 + 8;
    final left = widget.anchor.left.clamp(
      8.0,
      (screen.width - pillW - 8).clamp(8.0, screen.width),
    );
    // Above the button; below it when there is no room above.
    var top = widget.anchor.top - pillH - labelH - 4;
    final below = top < MediaQuery.of(context).padding.top + 8;
    if (below) top = widget.anchor.bottom + 8;

    final hotR = _hot == null ? null : kPickerReactions[_hot!];
    final halfLabel = hotR == null ? 0.0 : (hotR.label.length * 3.6 + 14);
    final labelX = hotR == null
        ? 0.0
        : (pad + (_hot! + 0.5) * itemW)
              .clamp(halfLabel, pillW - halfLabel)
              .toDouble();

    Widget label() => SizedBox(
      height: labelH,
      width: pillW,
      child: Stack(
        children: [
          if (hotR != null)
            Positioned(
              left: labelX,
              bottom: below ? null : 6,
              top: below ? 6 : null,
              child: FractionalTranslation(
                translation: const Offset(-0.5, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F2A37),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    hotR.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      // The label sits outside the white bar's Material, so it
                      // would otherwise get the debug double underline.
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final pill = Material(
      elevation: 12,
      shadowColor: const Color(0x40102A43),
      color: Colors.white,
      borderRadius: BorderRadius.circular(40),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pad, pad + 4, pad, pad + 4),
        child: MouseRegion(
          onExit: (_) => _setHot(null),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _setHot(_indexAt(e.localPosition.dx, itemW)),
            onPointerHover: (e) => _setHot(_indexAt(e.localPosition.dx, itemW)),
            onPointerMove: (e) => _setHot(_indexAt(e.localPosition.dx, itemW)),
            onPointerCancel: (_) => _setHot(null),
            onPointerUp: (e) {
              final i = _indexAt(e.localPosition.dx, itemW);
              if (i == null) {
                _setHot(null);
              } else {
                HapticFeedback.mediumImpact();
                Navigator.of(context).pop(kPickerReactions[i]);
              }
            },
            child: SizedBox(
              width: rowW,
              height: ring,
              child: Row(
                children: [
                  for (var i = 0; i < kPickerReactions.length; i++)
                    SizedBox(
                      width: itemW,
                      child: AnimatedBuilder(
                        animation: _pop,
                        builder: (_, child) {
                          final p = ((_pop.value - i * 0.06) / 0.5).clamp(
                            0.0,
                            1.0,
                          );
                          return Opacity(
                            opacity: p,
                            child: Transform.scale(
                              scale:
                                  0.2 + 0.8 * Curves.easeOutBack.transform(p),
                              child: child,
                            ),
                          );
                        },
                        child: Semantics(
                          button: true,
                          label: kPickerReactions[i].label,
                          child: AnimatedSlide(
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOut,
                            offset: _hot == i
                                ? const Offset(0, -0.28)
                                : Offset.zero,
                            child: AnimatedScale(
                              duration: const Duration(milliseconds: 140),
                              curve: Curves.easeOutBack,
                              scale: _hot == i ? 1.45 : 1,
                              child: Center(
                                child: Container(
                                  width: ring,
                                  height: ring,
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color:
                                          widget.current == kPickerReactions[i]
                                          ? kPickerReactions[i].color
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: ReactionBadge(
                                    kPickerReactions[i],
                                    size: ring - 4,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          child: SizedBox(
            width: pillW,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: below ? [pill, label()] : [label(), pill],
            ),
          ),
        ),
      ],
    );
  }
}

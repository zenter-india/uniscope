import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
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

/// The themed canvas of a post. The composer reuses it with a text field as
/// [body], so what you type is what the post will look like.
class ScopeCanvas extends StatelessWidget {
  const ScopeCanvas({
    super.key,
    required this.theme,
    required this.type,
    required this.author,
    required this.body,
    this.minHeight = 200,
    this.trailing,
  });

  final ScopeTheme theme;
  final PostType type;
  final String author;
  final Widget body;
  final double minHeight;

  /// Shown at the right of the footer (the composer puts the counter here).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ink = theme.ink;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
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
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(type.icon, size: 14, color: ink),
                          const SizedBox(width: 5),
                          Text(
                            type.label.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.3,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  body,
                  const SizedBox(height: 20),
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

TextStyle scopeTextStyle(ScopeTheme theme, PostSize size, bool bold) => TextStyle(
      fontSize: size.fontSize,
      height: 1.3,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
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
  });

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
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(color: Color(0x14102A43), blurRadius: 22, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(name: a.displayName, size: 42, solid: true, avatarUrl: a.avatarUrl),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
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
                        if (a.isMentor && a.isVerified) ...[
                          const SizedBox(width: 3),
                          const Icon(Icons.verified_rounded, size: 15, color: AppColors.primary),
                        ],
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: roleBg,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            a.roleLabel,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: roleFg),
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
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(Icons.more_horiz_rounded, color: AppColors.textSecondary),
                onSelected: (v) => switch (v) {
                  'edit' => onEdit?.call(),
                  'delete' => onDelete?.call(),
                  _ => onReport?.call(),
                },
                itemBuilder: (_) => post.mine
                    ? const [
                        PopupMenuItem(value: 'edit', child: Text('Edit post')),
                        PopupMenuItem(value: 'delete', child: Text('Delete post')),
                      ]
                    : const [PopupMenuItem(value: 'report', child: Text('Report post'))],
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
                    children:
                        scopeSpans(post.text, scopeTextStyle(theme, post.size, post.bold), theme),
                  ),
                  textAlign: post.align,
                ),
                if (post.poll != null) ...[
                  const SizedBox(height: 16),
                  PollView(
                    poll: post.poll!,
                    theme: theme,
                    onVote: onVote,
                  ),
                ],
              ],
            ),
          ),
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
                  post.saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  color: post.saved ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: 'Share',
                visualDensity: VisualDensity.compact,
                onPressed: onShare,
                icon: const Icon(Icons.ios_share_rounded, color: AppColors.textSecondary),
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
  const PollView({super.key, required this.poll, required this.theme, this.onVote});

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
              percent: showResults ? (total == 0 ? 0 : (o.votes * 100 / total).round()) : null,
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
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                            fontWeight: (mine || leading) ? FontWeight.w800 : FontWeight.w600,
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

/// The reaction button. Tap reacts with Spark (or takes the reaction back);
/// press and hold (or right-click) opens the picker. Once chosen, the button
/// shows the viewer's own reaction, and next to it the kinds people used and
/// the total.
class _ReactionChip extends StatelessWidget {
  const _ReactionChip({required this.post, required this.onReact});

  final ScopePost post;
  final void Function(Reaction? reaction) onReact;

  Future<void> _pick(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final mine = post.myReaction?.shown;
    final chosen = await showReactionPicker(
      context,
      box.localToGlobal(Offset.zero) & box.size,
      current: mine,
    );
    if (chosen == null) return;
    onReact(chosen == mine ? null : chosen);
  }

  @override
  Widget build(BuildContext context) {
    final mine = post.myReaction?.shown;
    final fg = mine?.color ?? AppColors.textSecondary;
    final top = post.topReactions();
    final total = post.totalReactions;
    return Builder(
      builder: (ctx) => Tooltip(
        message: 'Tap to Spark. Press and hold for more reactions.',
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => onReact(post.myReaction != null ? null : Reaction.helpful),
          onLongPress: () => _pick(ctx),
          onSecondaryTap: () => _pick(ctx),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: mine?.tint ?? Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: mine == null ? AppColors.border : mine.color.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: mine != null ? 1.2 : 1,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  child: Icon(
                    (mine ?? Reaction.helpful).let((r) => mine != null ? r.iconOn : r.icon),
                    size: 17,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  mine?.label ?? 'Spark',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: fg),
                ),
                if (total > 0) ...[
                  const SizedBox(width: 8),
                  _ReactionStack(kinds: top),
                  const SizedBox(width: 4),
                  Text(
                    '$total',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: mine == null ? AppColors.textSecondary : fg,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

/// Small overlapping circles, one per kind of reaction the post got.
class _ReactionStack extends StatelessWidget {
  const _ReactionStack({required this.kinds});
  final List<Reaction> kinds;

  @override
  Widget build(BuildContext context) {
    const size = 18.0;
    const overlap = 6.0;
    return SizedBox(
      width: size + (kinds.length - 1) * (size - overlap),
      height: size,
      child: Stack(
        children: [
          for (var i = kinds.length - 1; i >= 0; i--)
            Positioned(
              left: i * (size - overlap),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: kinds[i].tint,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Icon(kinds[i].iconOn, size: 10, color: kinds[i].color),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens the row of reactions just above [anchor] (the reaction button) and
/// returns the one chosen, or null if dismissed.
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
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 170),
    pageBuilder: (_, __, ___) => _ReactionPicker(anchor: anchor, current: current),
    transitionBuilder: (_, anim, __, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        alignment: Alignment.bottomLeft,
        child: child,
      ),
    ),
  );
}

class _ReactionPicker extends StatelessWidget {
  const _ReactionPicker({required this.anchor, this.current});
  final Rect anchor;
  final Reaction? current;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    const itemW = 58.0;
    const height = 76.0;
    final width = kPickerReactions.length * itemW + 16;
    final left = anchor.left.clamp(8.0, (screen.width - width - 8).clamp(8.0, screen.width));
    // Above the button; below it when there is no room above.
    var top = anchor.top - height - 8;
    if (top < MediaQuery.of(context).padding.top + 8) top = anchor.bottom + 8;

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          child: Material(
            elevation: 10,
            shadowColor: const Color(0x33102A43),
            color: Colors.white,
            borderRadius: BorderRadius.circular(38),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final r in kPickerReactions)
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.of(context).pop(r),
                      child: SizedBox(
                        width: itemW,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: r.tint,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: current == r ? r.color : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: Icon(r.iconOn, size: 22, color: r.color),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              r.label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: current == r ? FontWeight.w800 : FontWeight.w600,
                                color: current == r ? r.color : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'rich_text.dart';
import 'scope_post.dart';
import 'scope_post_card.dart';

/// A post as a small square tile, two to a row, on My posts and Saved posts.
/// Tapping it opens the whole post. The coloured card is the post's own theme;
/// long words fade out at the bottom instead of being cut off, a poll shows its
/// leading choices, and the counts sit along the foot.
class ScopePostTile extends StatelessWidget {
  const ScopePostTile({
    super.key,
    required this.post,
    required this.onOpen,
    this.onDelete,
    this.onReport,
    this.onUnsave,
  });

  final ScopePost post;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  /// Takes the post off the Saved list (shown only when the post is saved and
  /// is not the viewer's own).
  final VoidCallback? onUnsave;

  /// Words on a tile are drawn at about half the card's size, never smaller
  /// than readable and never huge.
  static double tileFont(double px) => (px * 0.55).clamp(12.0, 19.0);

  /// The leading choices of a poll, most votes first (the order they were
  /// written in breaks ties).
  static List<PollOption> topChoices(ScopePoll poll, [int max = 2]) {
    final indexed = poll.options.indexed.toList()
      ..sort((a, b) {
        final byVotes = b.$2.votes.compareTo(a.$2.votes);
        return byVotes != 0 ? byVotes : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed.take(max)) e.$2];
  }

  @override
  Widget build(BuildContext context) {
    final theme = post.scopeTheme;
    final ink = theme.ink;
    final poll = post.poll;
    final base = scopeTextStyle(
      theme,
      post.size,
      post.bold,
      type: post.type,
      font: postFontAt(fontOf(post.theme)),
    ).copyWith(fontSize: tileFont(sizePx(post.size)), height: 1.25);

    final menuItems = <PopupMenuEntry<String>>[
      if (onUnsave != null)
        const PopupMenuItem(value: 'unsave', child: Text('Remove from saved')),
      if (onDelete != null)
        const PopupMenuItem(value: 'delete', child: Text('Delete post')),
      if (onReport != null)
        const PopupMenuItem(value: 'report', child: Text('Report post')),
    ];

    return Semantics(
      button: true,
      label: '${post.type.label} post: ${plainPostText(post.text)}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onOpen,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: theme.colors,
                ),
              ),
              child: CustomPaint(
                painter: LensPainter(
                  ink.withValues(alpha: theme.dark ? 0.12 : 0.08),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Type label at the left, menu at the right.
                      SizedBox(
                        height: 28,
                        child: Row(
                          children: [
                            Flexible(
                              child: _TypeLabel(type: post.type, ink: ink),
                            ),
                            const Spacer(),
                            if (menuItems.isNotEmpty)
                              SizedBox(
                                width: 32,
                                height: 28,
                                child: PopupMenuButton<String>(
                                  tooltip: 'More',
                                  padding: EdgeInsets.zero,
                                  icon: Icon(
                                    Icons.more_horiz_rounded,
                                    size: 20,
                                    color: ink.withValues(alpha: 0.85),
                                  ),
                                  onSelected: (v) => switch (v) {
                                    'delete' => onDelete?.call(),
                                    'unsave' => onUnsave?.call(),
                                    _ => onReport?.call(),
                                  },
                                  itemBuilder: (_) => menuItems,
                                ),
                              )
                            else
                              const SizedBox(width: 32),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _Words(
                            post: post,
                            theme: theme,
                            base: base,
                            poll: poll,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _Counts(post: post, ink: ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeLabel extends StatelessWidget {
  const _TypeLabel({required this.type, required this.ink});
  final PostType type;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 13, color: ink),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              type.label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The post's words (fading out at the bottom when there are more than fit)
/// and, for a poll, its leading choices under them.
class _Words extends StatelessWidget {
  const _Words({
    required this.post,
    required this.theme,
    required this.base,
    required this.poll,
  });

  final ScopePost post;
  final ScopeTheme theme;
  final TextStyle base;
  final ScopePoll? poll;

  @override
  Widget build(BuildContext context) {
    final choices = poll == null
        ? const <PollOption>[]
        : ScopePostTile.topChoices(poll!);
    final total = poll?.totalVotes ?? 0;
    final text = Text.rich(
      TextSpan(
        children: scopeSpans(
          post.text,
          base,
          theme,
          sizeOf: (l) => ScopePostTile.tileFont(sizePx(l)),
        ),
      ),
      textAlign: post.align,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0, 0.7, 1],
            ).createShader(rect),
            // Not scrollable: it only clips what does not fit.
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: text,
            ),
          ),
        ),
        for (final o in choices) ...[
          const SizedBox(height: 4),
          _ChoicePill(
            text: o.text,
            percent: total == 0 ? null : (o.votes * 100 / total).round(),
            ink: theme.ink,
          ),
        ],
      ],
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.text,
    required this.percent,
    required this.ink,
  });
  final String text;
  final int? percent;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ink.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
          if (percent != null) ...[
            const SizedBox(width: 6),
            Text(
              '$percent%',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Reactions and comments (and a bookmark when the post is saved).
class _Counts extends StatelessWidget {
  const _Counts({required this.post, required this.ink});
  final ScopePost post;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, int n) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: ink.withValues(alpha: 0.9)),
        const SizedBox(width: 3),
        Text(
          '$n',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: ink.withValues(alpha: 0.9),
          ),
        ),
      ],
    );
    return Row(
      children: [
        item(Icons.bolt_rounded, post.totalReactions),
        const SizedBox(width: 12),
        item(Icons.chat_bubble_outline_rounded, post.commentCount),
        const Spacer(),
        if (post.saved)
          Icon(
            Icons.bookmark_rounded,
            size: 16,
            color: ink.withValues(alpha: 0.9),
          ),
        if (post.editedAt != null && !post.saved)
          Text(
            timeAgo(post.createdAt),
            style: TextStyle(fontSize: 11, color: ink.withValues(alpha: 0.7)),
          ),
      ],
    );
  }
}

/// How wide each of two tiles is in a row of [width] with [gap] between.
double tileWidth(double width, double gap) => math.max(0, (width - gap) / 2);

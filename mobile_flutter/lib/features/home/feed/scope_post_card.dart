import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'reaction_badge.dart';
import 'reactions_sheet.dart';
import 'rich_text.dart';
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
    this.fixedHeight,
    this.fitBody,
    this.centerText = false,
  });

  final ScopeTheme theme;
  final PostType type;
  final String author;
  final Widget body;

  /// Defaults to the post type's own height (a tip is compact).
  final double? minHeight;

  /// Shown at the right of the footer (the composer puts the counter here).
  final Widget? trailing;

  /// When set (the feed), the card is exactly this tall for every post, and the
  /// words are made to fit the room left for them through [fitBody], which is
  /// given that room's width and height.
  final double? fixedHeight;
  final Widget Function(double maxWidth, double maxHeight)? fitBody;

  /// True when the words are centred. A tip's words sit to the right of the
  /// round icon, so centred words would land right of the card's centre; this
  /// gives them as much room on the right as the icon takes on the left.
  final bool centerText;

  /// Room the tip's icon and gap take on the left of the words, beyond what
  /// the right edge's padding already takes (16 + 40 + 12 on the left, 18 on
  /// the right).
  static const _tipIconInset = 16 + 40 + 12 - 18.0;

  /// The words' column on a tip card, kept narrower on the right when centred.
  Widget _tipWords(Widget words) => centerText
      ? Padding(
          padding: const EdgeInsets.only(right: _tipIconInset),
          child: words,
        )
      : words;

  /// The words' room on a fixed-height card: [fitBody] fitted into what is left
  /// after the label and the footer, a short text sitting at the left middle.
  Widget _fixedArea() => LayoutBuilder(
    builder: (_, c) => Align(
      alignment: Alignment.centerLeft,
      child: fitBody != null ? fitBody!(c.maxWidth, c.maxHeight) : body,
    ),
  );

  Widget _typeChip(Color ink) {
    // Ask and poll wear a solid pill in the type's colour; the rest a tile.
    if (type == PostType.ask || type == PostType.poll) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: type.accent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(type.icon, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              type == PostType.ask ? 'QUESTION' : 'POLL',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: Colors.white,
              ),
            ),
          ],
        ),
      );
    }
    if (type == PostType.insight) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 30, color: type.accent),
          const SizedBox(width: 8),
          Text(
            'INSIGHT',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
              color: ink.withValues(alpha: 0.8),
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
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
    );
  }

  /// Height of everything on the card but the text: padding, the label, the
  /// gaps and the footer.
  static const _chromeHeight = 112.0;

  Widget _footer(Color ink) => Row(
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
  );

  @override
  Widget build(BuildContext context) {
    final ink = theme.ink;
    final isTip = type == PostType.tip;
    final fixed = fixedHeight != null;

    // A tip is a short sticker: a round bolt beside the words, a dashed edge.
    final Widget content = isTip && fixed
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: type.accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(type.icon, size: 22, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'QUICK TIP',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: ink.withValues(alpha: 0.75),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Expanded(child: _tipWords(_fixedArea())),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _footer(ink),
              ],
            ),
          )
        : isTip
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: type.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(type.icon, size: 22, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'QUICK TIP',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                              color: ink.withValues(alpha: 0.75),
                            ),
                          ),
                          const SizedBox(height: 4),
                          _tipWords(body),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _footer(ink),
              ],
            ),
          )
        : fixed
        ? Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(alignment: Alignment.centerLeft, child: _typeChip(ink)),
                const SizedBox(height: 12),
                Expanded(child: _fixedArea()),
                const SizedBox(height: 12),
                _footer(ink),
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(alignment: Alignment.centerLeft, child: _typeChip(ink)),
                const SizedBox(height: 16),
                // A short text sits in the middle of the card, not stuck in a
                // corner; a long one fills it and the card grows.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: math.max(
                      0,
                      (minHeight ?? type.canvasMinHeight) - _chromeHeight,
                    ),
                  ),
                  child: Align(alignment: Alignment.centerLeft, child: body),
                ),
                const SizedBox(height: 20),
                _footer(ink),
              ],
            ),
          );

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
          foregroundPainter: isTip
              ? _DashedEdgePainter(
                  type.accent.withValues(alpha: 0.8),
                  type.canvasRadius,
                )
              : null,
          child: fixed
              ? SizedBox(
                  height: fixedHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (type == PostType.insight)
                        Container(height: 6, color: type.accent),
                      Expanded(child: content),
                    ],
                  ),
                )
              : ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: minHeight ?? type.canvasMinHeight,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // An insight has a thick bar of its colour along the top.
                      if (type == PostType.insight)
                        Container(height: 6, color: type.accent),
                      content,
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// A dashed outline following the card's own rounded shape.
class _DashedEdgePainter extends CustomPainter {
  const _DashedEdgePainter(this.color, this.radius);
  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size).deflate(1.5);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addRRect(rrect);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedEdgePainter old) =>
      old.color != color || old.radius != radius;
}

/// The smallest size the words shrink to on a card. Below this they would be
/// too small to read, so the rest scrolls (writing) or is scaled down (feed).
const kMinCardTextPx = 11.0;

/// What a fixed card spends on itself: its padding, the type label, the gaps
/// and the footer. The words get the rest.
const kFixedCardChrome = 111.0;

/// Room kept for a poll's question above its options.
const kPollQuestionRoom = 64.0;

/// Side padding of the card's words (see [ScopeCanvas]).
const kFixedCardSide = 44.0;

/// A little room kept in the fit: a text box reserves a few pixels for its
/// cursor and fonts differ slightly between phones, so the last line never
/// ends up clipped.
const kFitSideSlack = 8.0;
const kFitHeightSlack = 4.0;

/// How much to scale the words (1 = not at all) so [text] fits [maxW] by
/// [maxH]: the more letters, or the bigger the sizes, the smaller everything
/// gets, down to [kMinCardTextPx]. The feed card and the writing card both use
/// this, so what you write is what people see.
double cardTextFit({
  required String text,
  required TextStyle base,
  required TextAlign align,
  required ScopeTheme theme,
  required double maxW,
  required double maxH,
  required TextScaler scaler,
}) {
  double heightAt(double f) {
    final tp = TextPainter(
      text: TextSpan(
        children: scopeSpans(
          text,
          f == 1 ? base : base.copyWith(fontSize: (base.fontSize ?? 23) * f),
          theme,
          sizeOf: (l) => sizePx(l) * f,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: math.max(20.0, maxW - kFitSideSlack));
    final h = tp.height;
    tp.dispose();
    return h;
  }

  maxH -= kFitHeightSlack;
  if (heightAt(1) <= maxH) return 1.0;
  final floor = (kMinCardTextPx / (base.fontSize ?? 23)).clamp(0.2, 1.0);
  if (heightAt(floor) > maxH) return floor;
  var lo = floor;
  var hi = 1.0;
  for (var i = 0; i < 9; i++) {
    final mid = (lo + hi) / 2;
    if (heightAt(mid) <= maxH) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// A poll card is the usual card, made taller only when its options would not
/// fit with room left for the question (so voting always stays on the card).
/// It depends on the options alone, so it does not change as the question is
/// typed; a long question just shrinks to fit.
double pollCardHeight(double width, ScopePoll poll, BuildContext context) {
  final areaW = math.max(40.0, width - kFixedCardSide);
  final need =
      kFixedCardChrome +
      kPollQuestionRoom +
      12 +
      pollHeight(poll, areaW, context);
  return math.max(width * ScopePostCard.cardAspect, need);
}

TextStyle scopeTextStyle(
  ScopeTheme theme,
  int size,
  bool bold, {
  PostType? type,
  PostFont font = PostFont.classic,
}) {
  // Classic is the app's own look, which still varies by kind of post; the
  // other fonts are the author's choice and look the same everywhere.
  final classic = font == PostFont.classic;
  return TextStyle(
    fontSize: sizePx(size),
    height: 1.3,
    fontWeight: font.weight ?? (bold ? FontWeight.w800 : FontWeight.w600),
    // A story reads like a personal note.
    fontStyle: classic && (type == PostType.story || type == PostType.insight)
        ? FontStyle.italic
        : FontStyle.normal,
    // An insight reads like a pulled quote, so it is set in a serif.
    fontFamily: classic
        ? (type == PostType.insight ? 'Georgia' : null)
        : font.family,
    fontFamilyFallback: classic && type == PostType.insight
        ? const ['Times New Roman', 'serif']
        : null,
    color: theme.ink,
  );
}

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
    this.onDelete,
    this.onReport,
    this.onOpenAuthor,
    this.onChatAuthor,
    this.talkLabel,
    this.onTalk,
    this.reactKey,
    this.commentKey,
  });

  /// Keys for the reaction and comment buttons, given to the first post in
  /// the feed so the first-time tour can point at them.
  final GlobalKey? reactKey;
  final GlobalKey? commentKey;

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
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  /// Open the author's profile (a mentor's page), and start a chat with them.
  final VoidCallback? onOpenAuthor;
  final VoidCallback? onChatAuthor;

  /// Every card in the feed is this much taller than it is wide (a poll grows
  /// taller only as far as its options need, see [pollCardHeight]).
  static const cardAspect = 0.6;

  /// The post's words at the largest size that fits [maxW] by [maxH]: the more
  /// letters (or the bigger the sizes), the smaller everything gets, so the
  /// words never run out of the card. A poll's options sit under the words.
  Widget _fitBody(
    BuildContext context,
    ScopeTheme theme,
    double maxW,
    double maxH,
  ) {
    final base = scopeTextStyle(
      theme,
      post.size,
      post.bold,
      type: post.type,
      font: postFontAt(fontOf(post.theme)),
    );
    final poll = post.poll;
    final pollH = poll == null ? 0.0 : 12.0 + pollHeight(poll, maxW, context);
    final textMaxH = math.max(48.0, maxH - pollH);
    final scaler = MediaQuery.textScalerOf(context);

    final fit = cardTextFit(
      text: post.text,
      base: base,
      align: post.align,
      theme: theme,
      maxW: maxW,
      maxH: textMaxH,
      scaler: scaler,
    );
    TextSpan spansAt(double f) => TextSpan(
      children: scopeSpans(
        post.text,
        f == 1 ? base : base.copyWith(fontSize: (base.fontSize ?? 23) * f),
        theme,
        sizeOf: (l) => sizePx(l) * f,
      ),
    );

    // The scale-down is only a safety net (the smallest size, a long poll).
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: maxW,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(spansAt(fit), textAlign: post.align),
            if (poll != null) ...[
              const SizedBox(height: 12),
              PollView(poll: poll, theme: theme, onVote: onVote, compact: true),
            ],
          ],
        ),
      ),
    );
  }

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
    // The coloured card runs edge to edge; the rows around it keep their own
    // side room.
    const side = EdgeInsets.symmetric(horizontal: 14);
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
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
          Padding(
            padding: side,
            child: Row(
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
                    'delete' => onDelete?.call(),
                    'profile' => onOpenAuthor?.call(),
                    'chat' => onChatAuthor?.call(),
                    _ => onReport?.call(),
                  },
                  itemBuilder: (_) => post.mine
                      ? const [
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
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) => ScopeCanvas(
              theme: theme,
              type: post.type,
              author: a.displayName,
              // c.maxWidth is already inside the card's own border.
              fixedHeight: post.poll == null
                  ? c.maxWidth * cardAspect
                  : pollCardHeight(c.maxWidth, post.poll!, context),
              centerText: post.align == TextAlign.center,
              fitBody: (w, h) => _fitBody(context, theme, w, h),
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
                          font: postFontAt(fontOf(post.theme)),
                        ),
                        theme,
                      ),
                    ),
                    textAlign: post.align,
                  ),
                  if (post.poll != null) ...[
                    const SizedBox(height: 16),
                    PollView(
                      poll: post.poll!,
                      theme: theme,
                      onVote: onVote,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (talkLabel != null && onTalk != null) ...[
            const SizedBox(height: 10),
            Padding(
              padding: side,
              child: Material(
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
            ),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: side,
            child: Row(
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
                          child: KeyedSubtree(
                            key: reactKey,
                            child: _ReactionChip(post: post, onReact: onReact),
                          ),
                        ),
                        KeyedSubtree(
                          key: commentKey,
                          child: _CountChip(
                            icon: Icons.chat_bubble_outline_rounded,
                            count: post.commentCount,
                            tooltip: 'Comments',
                            onTap: onComments,
                          ),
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
          ),
        ],
      ),
    );
  }
}

/// The font size and gap the compact poll rows use.
const kCompactOptionFont = 14.0;
double compactGap(bool compact) => compact ? 6 : 8;

/// How tall a compact [PollView] is at [width]: each option's rows (up to two
/// lines) with its padding, the gaps, and the line of counts underneath. The
/// feed card gives the question whatever this leaves.
double pollHeight(ScopePoll poll, double width, BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  // Row padding (14 each side) and, when results show, room for "100%".
  final textW = math.max(40.0, width - 28 - 48);
  var h = 0.0;
  for (final o in poll.options) {
    final tp = TextPainter(
      text: TextSpan(
        text: o.text,
        style: const TextStyle(
          fontSize: kCompactOptionFont,
          height: 1.2,
          fontWeight: FontWeight.w800,
        ),
      ),
      maxLines: 2,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: textW);
    h += math.max(36.0, tp.height + 14) + compactGap(true);
    tp.dispose();
  }
  // the 2px spacer and the votes / time line
  // (a few pixels of slack: fonts differ a little between phones)
  return h + 2 + 18 * scaler.scale(1) + 8;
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
    this.compact = false,
  });

  final ScopePoll poll;
  final ScopeTheme theme;
  final void Function(String optionId)? onVote;

  /// Slimmer rows, for the fixed-size feed card where the question and the
  /// options have to share a small space (see [pollHeight]).
  final bool compact;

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
            padding: EdgeInsets.only(bottom: compactGap(widget.compact)),
            child: _PollOptionRow(
              compact: widget.compact,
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
                // One line in the fixed card, so its height can be planned.
                maxLines: widget.compact ? 1 : null,
                overflow: widget.compact ? TextOverflow.ellipsis : null,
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
    this.compact = false,
  });

  final bool compact;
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
          constraints: BoxConstraints(minHeight: compact ? 36 : 46),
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
                  padding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: compact ? 7 : 11,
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
                          maxLines: compact ? 2 : null,
                          overflow: compact ? TextOverflow.ellipsis : null,
                          style: TextStyle(
                            fontSize: compact ? kCompactOptionFont : 15,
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

  /// A plain tap likes with Spark at once and also opens the list, so someone
  /// who wants a different reaction can switch without a long press. Tapping a
  /// reaction you already gave takes it back.
  Future<void> _tap(BuildContext context) async {
    if (widget.post.myReaction != null) {
      widget.onReact(null);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    widget.onReact(Reaction.helpful);
    if (box == null) return;
    final chosen = await showReactionPicker(
      context,
      box.localToGlobal(Offset.zero) & box.size,
      current: Reaction.helpful,
      autoClose: const Duration(milliseconds: 2500),
    );
    // Dismissing, or choosing Spark again, keeps the like that was just given.
    if (chosen == null || chosen == Reaction.helpful) return;
    widget.onReact(chosen);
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
                ? 'Like with Spark, or pick another reaction'
                : 'Your reaction: ${mine.label}. Tap to take it back, hold to change',
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => _tap(ctx),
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
  Duration? autoClose,
}) {
  return showGeneralDialog<Reaction>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close reactions',
    // No dimming: the post stays fully visible behind the small bar.
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (_, __, ___) =>
        _ReactionPicker(anchor: anchor, current: current, autoClose: autoClose),
    transitionBuilder: (_, anim, __, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

/// The row of reactions. The icons pop in one after another. Touching,
/// hovering, or sliding a finger across them enlarges the one under the
/// pointer and shows its name above it; letting go (or clicking) chooses it.
class _ReactionPicker extends StatefulWidget {
  const _ReactionPicker({required this.anchor, this.current, this.autoClose});
  final Rect anchor;
  final Reaction? current;

  /// Closes the bar by itself after this long (used after a plain tap, so it
  /// never lingers over the post).
  final Duration? autoClose;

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
  Timer? _autoClose;

  @override
  void initState() {
    super.initState();
    final d = widget.autoClose;
    if (d != null) {
      _autoClose = Timer(d, () {
        if (mounted && _hot == null) Navigator.of(context).maybePop();
      });
    }
  }

  @override
  void dispose() {
    _autoClose?.cancel();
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
    // A small bar: eight items fit a narrow phone (never above 38 px each).
    final itemW = ((screen.width - 40) / kPickerReactions.length)
        .clamp(30.0, 38.0)
        .toDouble();
    final ring = itemW - 4;
    const pad = 6.0;
    const labelH = 28.0;
    final rowW = kPickerReactions.length * itemW;
    final pillW = rowW + pad * 2;
    final pillH = ring + 12;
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
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F2A37),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    hotR.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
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
      elevation: 5,
      shadowColor: const Color(0x33102A43),
      color: Colors.white,
      borderRadius: BorderRadius.circular(40),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pad, 6, pad, 6),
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
                                ? const Offset(0, -0.2)
                                : Offset.zero,
                            child: AnimatedScale(
                              duration: const Duration(milliseconds: 140),
                              curve: Curves.easeOutBack,
                              scale: _hot == i ? 1.3 : 1,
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

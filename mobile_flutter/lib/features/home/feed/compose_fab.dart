import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/app_widgets.dart';
import 'community_feed_controller.dart';
import 'scope_composer.dart';
import 'scope_post.dart';

/// Opens the composer for [type] and puts the new post at the top of the Home
/// feed. [hint] replaces the placeholder text (used for the question of the
/// day, so the question is what you see while writing your answer).
Future<void> composeFromHome(
  BuildContext context,
  WidgetRef ref, {
  PostType type = PostType.insight,
  String? hint,
}) async {
  if (ref.read(communityBannedProvider).value ?? false) {
    showAppSnackBar(context, "You can't post in the community right now.");
    return;
  }
  final name = ref.read(authControllerProvider).user?.displayName ?? 'You';
  final post = await showScopeComposer(
    context,
    author: name,
    initialType: type,
    hint: hint,
  );
  if (post == null || !context.mounted) return;
  ref.read(communityFeedProvider(FeedFilter.all).notifier).upsert(post);
  showAppSnackBar(context, 'Posted to the community.');
}

const _typeStyles = {
  PostType.insight: (Color(0xFFE1F5EE), Color(0xFF0F6E56)),
  PostType.ask: (Color(0xFFEEEDFE), Color(0xFF534AB7)),
  PostType.tip: (Color(0xFFFAECE7), Color(0xFF993C1D)),
  PostType.story: (Color(0xFFEAF3DE), Color(0xFF3B6D11)),
  PostType.poll: (Color(0xFFE6F1FB), Color(0xFF185FA5)),
};

/// The round teal button that starts a post: the scope lens with a plus.
/// Tapping it fans out the five kinds of post (Insight, Ask, Tip, Story, Poll).
class LensFab extends ConsumerWidget {
  const LensFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Builder(
      builder: (ctx) => Semantics(
        button: true,
        label: 'Create a post',
        child: GestureDetector(
          onTap: () async {
            final box = ctx.findRenderObject() as RenderBox?;
            if (box == null) return;
            final type = await showComposeMenu(
              ctx,
              box.localToGlobal(Offset.zero) & box.size,
            );
            if (type != null && ctx.mounted) {
              await composeFromHome(ctx, ref, type: type);
            }
          },
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryDark,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x662E6B78),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: const Center(
              child: CustomPaint(
                size: Size(26, 26),
                painter: LensPlusPainter(Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A scope lens with a plus inside it.
class LensPlusPainter extends CustomPainter {
  const LensPlusPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 56);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(25, 25), 14, p..strokeWidth = 6);
    canvas.drawLine(
      const Offset(36, 36),
      const Offset(48, 48),
      p..strokeWidth = 6,
    );
    canvas.drawLine(
      const Offset(25, 19),
      const Offset(25, 31),
      p..strokeWidth = 5,
    );
    canvas.drawLine(
      const Offset(19, 25),
      const Offset(31, 25),
      p..strokeWidth = 5,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(LensPlusPainter old) => old.color != color;
}

/// The kinds of post, stacked above [anchor] (the lens button) over a dimmed
/// screen. Returns the one chosen, or null if dismissed.
Future<PostType?> showComposeMenu(BuildContext context, Rect anchor) {
  return showGeneralDialog<PostType>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x8C0F1C24),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => _ComposeMenu(anchor: anchor),
    transitionBuilder: (_, anim, __, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

class _ComposeMenu extends StatefulWidget {
  const _ComposeMenu({required this.anchor});
  final Rect anchor;

  @override
  State<_ComposeMenu> createState() => _ComposeMenuState();
}

class _ComposeMenuState extends State<_ComposeMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    final types = PostType.values;
    return Stack(
      children: [
        Positioned(
          right: screen.width - widget.anchor.right,
          bottom: screen.height - widget.anchor.top + 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The one nearest the button appears first.
              for (var i = 0; i < types.length; i++)
                _MenuItem(
                  type: types[i],
                  animation: _c,
                  // 0 = nearest the button
                  order: types.length - 1 - i,
                  onTap: () => Navigator.of(context).pop(types[i]),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.type,
    required this.animation,
    required this.order,
    required this.onTap,
  });

  final PostType type;
  final Animation<double> animation;
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _typeStyles[type]!;
    return AnimatedBuilder(
      animation: animation,
      builder: (_, child) {
        final p = ((animation.value - order * 0.09) / 0.55).clamp(0.0, 1.0);
        final e = Curves.easeOutBack.transform(p);
        return Opacity(
          opacity: p,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - e)),
            child: Transform.scale(
              scale: 0.85 + 0.15 * e,
              alignment: Alignment.centerRight,
              child: child,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Colors.white,
          elevation: 6,
          shadowColor: const Color(0x33102A43),
          borderRadius: BorderRadius.circular(99),
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(type.icon, size: 19, color: fg),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    type.label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      decoration: TextDecoration.none,
                    ),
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

/// The "Ask or share something" bar at the top of the community feed: your
/// avatar and a soft pill. It replaces the floating button, which sat on top of
/// the posts' menus. Tapping it fans out the five kinds of post.
class ComposeBar extends ConsumerWidget {
  const ComposeBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(authControllerProvider).user?.displayName;
    return Builder(
      builder: (ctx) => Semantics(
        button: true,
        label: 'Create a post',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final box = ctx.findRenderObject() as RenderBox?;
            if (box == null) return;
            final type = await showComposeMenu(
              ctx,
              box.localToGlobal(Offset.zero) & box.size,
            );
            if (type != null && ctx.mounted) {
              await composeFromHome(ctx, ref, type: type);
            }
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0xFFD6E9E5)),
            ),
            child: Row(
              children: [
                AppAvatar(name: name ?? 'You', size: 32, solid: true),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Ask or share something…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primaryDark,
                  ),
                  child: const Center(
                    child: CustomPaint(
                      size: Size(18, 18),
                      painter: LensPlusPainter(Colors.white),
                    ),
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

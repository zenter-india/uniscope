import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/app_widgets.dart' show showAppSnackBar;
import 'coach_targets.dart';
import 'community_feed_controller.dart';
import 'mentor_stories.dart' show storyPostsProvider;
import 'scope_composer.dart';
import 'scope_post.dart';
import 'story_composer.dart';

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
  final user = ref.read(authControllerProvider).user;
  final name = user?.displayName ?? 'You';
  // A story has its own maker (a campus moment), not the post composer.
  final post = type == PostType.story
      ? await showStoryComposer(context, mentor: user?.role == UserRole.mentor)
      : await showScopeComposer(
          context,
          author: name,
          initialType: type,
          hint: hint,
        );
  if (post == null || !context.mounted) return;
  if (post.type == PostType.story) {
    // A story lives in the circles for a day, not in the feed.
    ref.invalidate(storyPostsProvider);
    showAppSnackBar(context, 'Story added. It disappears after 24 hours.');
    return;
  }
  ref.read(communityFeedProvider(FeedFilter.all).notifier).upsert(post);
  showAppSnackBar(context, 'Posted to the community.');
}

/// The kinds of post the pencil offers. A story is added from the "+" on
/// "Your story", so it is not one of them.
const _menuTypes = [
  PostType.insight,
  PostType.ask,
  PostType.tip,
  PostType.poll,
];

const _typeStyles = {
  PostType.insight: (Color(0xFFE1F5EE), Color(0xFF0F6E56)),
  PostType.ask: (Color(0xFFEEEDFE), Color(0xFF534AB7)),
  PostType.tip: (Color(0xFFFAECE7), Color(0xFF993C1D)),
  PostType.poll: (Color(0xFFE6F1FB), Color(0xFF185FA5)),
};

/// The kinds of post, dropping down from [anchor] (the pencil) over a dimmed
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
    duration: const Duration(milliseconds: 420),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: widget.anchor.left,
          top: widget.anchor.bottom + 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The one nearest the pencil appears first.
              for (var i = 0; i < _menuTypes.length; i++)
                _MenuItem(
                  type: _menuTypes[i],
                  animation: _c,
                  order: i,
                  onTap: () => Navigator.of(context).pop(_menuTypes[i]),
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
            offset: Offset(0, -16 * (1 - e)),
            child: Transform.scale(
              scale: 0.85 + 0.15 * e,
              alignment: Alignment.centerLeft,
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

/// Size of the two icons in the Home header (the pencil on the left and the
/// bell on the right), so they always match.
const double kHomeHeaderIconSize = 26;

/// The plain pencil icon at the top left of Home, drawn like the bell on the
/// right (outlined, same colour, no background). Tapping it drops down the
/// kinds of post (Insight, Ask, Tip, Poll) over a dimmed screen; the one you
/// pick opens the composer. A story is added from the "+" on "Your story".
class CreatePostButton extends ConsumerWidget {
  const CreatePostButton({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    if (ref.read(communityBannedProvider).value ?? false) {
      showAppSnackBar(context, "You can't post in the community right now.");
      return;
    }
    final box = context.findRenderObject() as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final type = await showComposeMenu(context, anchor);
    if (type == null || !context.mounted) return;
    await composeFromHome(context, ref, type: type);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return KeyedSubtree(
      key: CoachTargets.pen,
      child: Semantics(
        button: true,
        label: 'Create a post',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _open(context, ref),
          // 44px square: the icon is plain now, the tap area stays comfortable.
          child: const SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Icon(
                Icons.edit_outlined,
                size: kHomeHeaderIconSize,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'compose_fab.dart' show CreatePostButton, kHomeHeaderIconSize;
import 'scope_post_card.dart' show LensPainter;

/// The compact Home header: the pencil that starts a post on the left, the
/// Uniscope wordmark in the middle, and the notification bell on the right
/// (both icons the same size). A faint scope lens sits behind it (the Uniscope
/// signature). It keeps the first card and the first post on screen when Home
/// opens. Shared by the aspirant and mentor Home. (The mentor's Calls switch
/// lives in the Discover, Mentors and Sessions app bars, not here.)
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFDDF1EC), Color(0xFFF4F8F7)],
        ),
      ),
      padding: EdgeInsets.fromLTRB(AppSpacing.md, top + 2, AppSpacing.md, 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -28,
            top: -top - 20,
            child: IgnorePointer(
              child: CustomPaint(
                size: const Size(190, 190),
                painter: LensPainter(AppColors.primary.withValues(alpha: 0.10)),
              ),
            ),
          ),
          // Both sides share the space beside the wordmark equally, so the
          // wordmark stays in the middle of the screen.
          Row(
            children: [
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CreatePostButton(),
                ),
              ),
              const UniscopeWordmark(),
              const Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: NotificationBell(
                    color: AppColors.textPrimary,
                    size: kHomeHeaderIconSize,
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

/// The Uniscope name in the brand lettering from the logo: navy "UNI", teal
/// "SCOPE" with a plain "O", and the graduation cap over the left arm of the
/// "U" as in the logo. It is the logo's own lettering
/// (assets/logo/uniscope_wordmark.png), not text set in a font.
class UniscopeWordmark extends StatelessWidget {
  const UniscopeWordmark({super.key, this.height = 30});

  /// Height of the image, cap included; the width follows the image's own
  /// proportions. 30 keeps the name readable (about half a phone's width) and
  /// in proportion to the pen and bell beside it, like the wordmark in
  /// Instagram's header, with the graduation cap still easy to see.
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Uniscope',
      excludeSemantics: true,
      child: Image.asset(
        'assets/logo/uniscope_wordmark.png',
        height: height,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

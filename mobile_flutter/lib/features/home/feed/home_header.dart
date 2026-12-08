import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'scope_post_card.dart' show LensPainter;

/// The compact Home header: the Uniscope mark, a short greeting with the
/// person's name in the brand teal, the notification bell and the avatar. A
/// faint scope lens sits behind it (the Uniscope signature). It replaces the
/// tall campus illustration so the first card and the first post show on opening.
/// Shared by the aspirant and mentor Home.
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({
    super.key,
    required this.greeting,
    required this.firstName,
    required this.displayName,
    required this.avatarUrl,
    this.trailing,
  });

  final String greeting;
  final String? firstName;
  final String? displayName;
  final String? avatarUrl;

  /// Extra control before the bell (the mentor's Calls switch).
  final Widget? trailing;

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
      padding: EdgeInsets.fromLTRB(AppSpacing.md, top + 14, AppSpacing.md, 16),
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
          Row(
            children: [
              // The Uniscope mark.
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A2E6B78),
                      blurRadius: 14,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/logo/uniscope_icon.png',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: const TextStyle(
                        fontSize: AppFont.sm,
                        fontWeight: AppFont.semibold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Hi, '),
                          TextSpan(
                            text: firstName ?? 'there',
                            style: const TextStyle(
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 25,
                        height: 1.15,
                        fontWeight: AppFont.extraBold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14102A43),
                        blurRadius: 14,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: trailing,
                ),
                const SizedBox(width: 8),
              ],
              const NotificationBell(color: AppColors.textPrimary),
              if (displayName != null) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => context.go('/profile'),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF5DCAA5),
                        width: 2,
                      ),
                    ),
                    child: AppAvatar(
                      name: displayName!,
                      size: 38,
                      solid: true,
                      avatarUrl: avatarUrl,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

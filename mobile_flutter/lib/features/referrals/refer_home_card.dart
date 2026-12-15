import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../home/feed/scope_post_card.dart' show LensPainter;

/// UNI-43 — the Refer & Earn card at the top of Home. A slim banner so the
/// first post stays in view: the gift on the left, what you earn (the amount
/// big and in orange) with a line under it in the middle, and a clear
/// "Invite now" button on the right. A small NEW tab hangs from its top edge
/// until Refer & Earn has been opened. Once you have started it shows how
/// you're doing instead of the how-it-works line.
/// Hidden while an admin has paused the programme, and until the summary has
/// loaded (it never blocks or delays the screen).
class ReferHomeCard extends ConsumerWidget {
  const ReferHomeCard({super.key, this.margin = EdgeInsets.zero});
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role =
        ref.watch(authControllerProvider).user?.role ?? UserRole.aspirant;
    final summary = ref.watch(referralsProvider).asData?.value;
    if (summary == null || !summary.enabled) return const SizedBox.shrink();
    // The official Uniscope account doesn't refer or earn.
    if (ref.watch(authControllerProvider).user?.isOfficial ?? false) {
      return const SizedBox.shrink();
    }
    final isNew = ref.watch(referralIsNewProvider);
    final reward = summary.code == null
        ? referralRewardLabel(role)
        : summary.rewardLabel;
    final started = summary.invitedCount > 0;

    return Padding(
      padding: margin,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => context.push('/profile/referrals'),
          child: Ink(
            decoration: BoxDecoration(
              gradient: AppGradients.brand,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              boxShadow: AppShadows.raised,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Stack(
                children: [
                  // A faint scope lens, the Uniscope signature, behind the text.
                  Positioned(
                    right: -30,
                    bottom: -56,
                    child: IgnorePointer(
                      child: CustomPaint(
                        size: const Size(150, 150),
                        painter: LensPainter(
                          Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.card_giftcard_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(text: 'Earn '),
                                    TextSpan(
                                      text: reward,
                                      style: const TextStyle(
                                        color: AppColors.accent,
                                        fontSize: 20,
                                        fontWeight: AppFont.extraBold,
                                      ),
                                    ),
                                    const TextSpan(
                                      text: '\nfor every PG mentor you invite',
                                    ),
                                  ],
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: AppFont.bold,
                                  color: Colors.white,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                started
                                    ? '${summary.earnedLabel} earned · ${summary.invitedCount} invited · ${summary.waitingCount} waiting'
                                    : 'Share your code. ${summary.everyoneGetsLabel} once they are verified.',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.2,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(AppRadius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                started ? 'Invite more' : 'Invite now',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: AppFont.bold,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isNew)
                    Positioned(
                      top: 0,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 1,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(6),
                          ),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: AppFont.bold,
                            letterSpacing: 0.8,
                            color: AppColors.textPrimary,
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
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../home/feed/scope_post_card.dart' show LensPainter;

/// UNI-43 — the Refer & Earn card at the top of Home. Bigger and brighter than
/// the small card on Wallet: it says what you earn, shows how you're doing
/// once you've started, and has a clear "Invite now" button. Kept compact so
/// the posts below it stay in view.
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
                    right: -34,
                    bottom: -44,
                    child: IgnorePointer(
                      child: CustomPaint(
                        size: const Size(170, 170),
                        painter: LensPainter(
                          Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (isNew) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.circular(6),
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
                                const SizedBox(height: 4),
                              ],
                              Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(text: 'Earn '),
                                    TextSpan(
                                      text: reward,
                                      style: const TextStyle(
                                        color: AppColors.accent,
                                        fontSize: AppFont.xl,
                                        fontWeight: AppFont.extraBold,
                                      ),
                                    ),
                                    const TextSpan(
                                      text: '\nfor every PG mentor you invite',
                                    ),
                                  ],
                                ),
                                style: const TextStyle(
                                  fontSize: AppFont.md,
                                  fontWeight: AppFont.bold,
                                  color: Colors.white,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                started
                                    ? '${summary.earnedLabel} earned · ${summary.invitedCount} invited · ${summary.waitingCount} waiting'
                                    : 'Share your code. ${summary.everyoneGetsLabel} once they are verified.',
                                style: const TextStyle(
                                  fontSize: AppFont.xs,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.full,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      started ? 'Invite more' : 'Invite now',
                                      style: const TextStyle(
                                        fontSize: AppFont.sm,
                                        fontWeight: AppFont.bold,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 15,
                                      color: AppColors.primaryDark,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 12,
                                offset: Offset(0, 5),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.card_giftcard_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ],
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

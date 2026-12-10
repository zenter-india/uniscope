import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';

/// UNI-43 — the Refer & Earn card at the top of Home. Bigger and brighter than
/// the small card on Wallet: it says what you earn, shows how you're doing
/// once you've started, and has a clear "Invite now" button.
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
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              gradient: AppGradients.brand,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              boxShadow: AppShadows.raised,
            ),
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
                            vertical: 2,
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
                        const SizedBox(height: 6),
                      ],
                      Text(
                        'Earn $reward for every PG mentor you invite',
                        style: const TextStyle(
                          fontSize: AppFont.lg,
                          fontWeight: AppFont.bold,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        started
                            ? '${summary.earnedLabel} earned · ${summary.invitedCount} invited · ${summary.waitingCount} waiting'
                            : 'Share your code. ${summary.everyoneGetsLabel} once they are verified.',
                        style: const TextStyle(
                          fontSize: AppFont.xs,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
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
                                fontSize: AppFont.sm,
                                fontWeight: AppFont.bold,
                                color: AppColors.primaryDark,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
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
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.card_giftcard_rounded,
                    color: Colors.white,
                    size: 34,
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';

/// UNI-43 — a compact "Invite mentors, earn ₹50" card for Home and Wallet,
/// opening Refer & Earn. Hidden while an admin has paused the programme
/// (it never blocks or delays the screen: shown only once the summary loads).
class ReferBanner extends ConsumerWidget {
  const ReferBanner({super.key, this.margin = EdgeInsets.zero});
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role =
        ref.watch(authControllerProvider).user?.role ?? UserRole.aspirant;
    final summary = ref.watch(referralsProvider).asData?.value;
    if (summary == null || !summary.enabled) return const SizedBox.shrink();
    final reward = summary.code == null
        ? referralRewardLabel(role)
        : summary.rewardLabel;
    final invited = summary.invitedCount;

    return Padding(
      padding: margin,
      child: AppCard(
        color: AppColors.primaryLight,
        onTap: () => context.push('/profile/referrals'),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                Icons.card_giftcard_rounded,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invite PG mentors, earn $reward',
                    style: const TextStyle(
                      fontSize: AppFont.md,
                      fontWeight: AppFont.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    invited == 0
                        ? 'Share your code. ${summary.everyoneGetsLabel} for every PG mentor you invite who gets verified.'
                        : '$invited joined with your code so far. Invite more mentors.',
                    style: const TextStyle(
                      fontSize: AppFont.xs,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.primaryDark,
            ),
          ],
        ),
      ),
    );
  }
}

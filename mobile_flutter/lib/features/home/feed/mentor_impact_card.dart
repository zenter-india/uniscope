import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../mentor_home_screen.dart' show mentorDashboardStatsProvider;
import 'community_feed_controller.dart';

/// Mentor Home: what the mentor got from being on Uniscope this week, so there
/// is a reason to come back. Earnings and calls come from the dashboard stats;
/// Sparks are added up over the mentor's own posts (the ones already loaded).
/// A nudge under the numbers points at the next thing that earns more.
class MentorImpactCard extends ConsumerWidget {
  const MentorImpactCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(mentorDashboardStatsProvider).asData?.value;
    final mine = ref.watch(communityFeedProvider(FeedFilter.mine));
    if (stats == null) return const SizedBox.shrink();

    final sparks = mine.posts.fold<int>(0, (n, p) => n + p.totalReactions);
    final earned = stats.weeklyEarningsMinor ~/ 100;
    final nudge = mine.posts.isEmpty
        ? 'Share a Tip or an Insight so aspirants get to know you.'
        : stats.totalSessionsCount == 0
        ? 'Keep Calls on so aspirants who read your posts can book you.'
        : 'Posts that help are what bring aspirants to your profile.';

    return GestureDetector(
      onTap: () => context.go('/dashboard'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your impact this week',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Stat(value: '₹$earned', label: 'Earned'),
                _Stat(
                  value: '${stats.totalSessionsCount}',
                  label: 'Sessions so far',
                ),
                _Stat(value: '$sparks', label: 'Sparks on posts'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              nudge,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.primaryDark,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}

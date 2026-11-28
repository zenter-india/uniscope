import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/referrals_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import 'referral_widgets.dart';

/// UNI-43 — everyone this user invited, newest first, with a filter and a
/// step-by-step tracker on each. Only public aliases are shown.
class MyReferralsScreen extends ConsumerStatefulWidget {
  const MyReferralsScreen({super.key});

  @override
  ConsumerState<MyReferralsScreen> createState() => _MyReferralsScreenState();
}

enum _Filter { all, paid, verifying }

class _MyReferralsScreenState extends ConsumerState<MyReferralsScreen> {
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    // Fresh data every time the list opens (see ReferEarnScreen).
    Future.microtask(() => ref.invalidate(referralsProvider));
  }

  bool _matches(ReferralEntry e, _Filter f) => switch (f) {
    _Filter.all => true,
    _Filter.paid => e.status == ReferralStatus.rewarded,
    _Filter.verifying => e.status == ReferralStatus.awaitingVerification,
  };

  @override
  Widget build(BuildContext context) {
    final role =
        ref.watch(authControllerProvider).user?.role ?? UserRole.aspirant;
    final summaryAsync = ref.watch(referralsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My referrals')),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(referralsProvider),
            child: const Text("Couldn't load. Try again"),
          ),
        ),
        data: (summary) {
          final reward = summary.code == null
              ? referralRewardLabel(role)
              : summary.rewardLabel;
          final entries = [...summary.entries]
            ..sort((a, b) => b.joinedOn.compareTo(a.joinedOn));
          if (entries.isEmpty) return const _Empty();
          final shown = entries.where((e) => _matches(e, _filter)).toList();
          int count(_Filter f) => entries.where((e) => _matches(e, f)).length;

          return RefreshIndicator(
            onRefresh: () => ref.refresh(referralsProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              children: [
                // Wraps onto a second line on narrow phones, so every
                // filter is always visible (no sideways scrolling).
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final f in _Filter.values)
                      ChoiceChip(
                        label: Text('${_label(f)} ${count(f)}'),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: _filter == f
                              ? Colors.white
                              : AppColors.textPrimary,
                          fontWeight: AppFont.medium,
                        ),
                        showCheckmark: false,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      'No one here yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                else
                  for (final e in shown)
                    _ReferralCard(entry: e, reward: reward),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Only aliases are shown, never real names or phone numbers.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppFont.xs,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _label(_Filter f) => switch (f) {
    _Filter.all => 'All',
    _Filter.paid => 'Paid',
    _Filter.verifying => 'Verifying',
  };
}

class _ReferralCard extends StatelessWidget {
  const _ReferralCard({required this.entry, required this.reward});
  final ReferralEntry entry;
  final String reward;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ReferralAvatar(alias: entry.alias),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.alias,
                      style: const TextStyle(
                        fontSize: AppFont.md,
                        fontWeight: AppFont.semibold,
                      ),
                    ),
                    Text(
                      referralSubtitle(entry),
                      style: const TextStyle(
                        fontSize: AppFont.xs,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              ReferralStatusPill(entry: entry, reward: reward),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.sm),
          ReferralProgress(entry: entry, reward: reward),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.group_add_outlined, size: 48, color: AppColors.primary),
          SizedBox(height: AppSpacing.sm),
          Text(
            'Invite your first PG mentor',
            style: TextStyle(fontSize: AppFont.lg, fontWeight: AppFont.bold),
          ),
          SizedBox(height: 4),
          Text(
            'Share your code from Refer and earn. Everyone who joins with it shows up here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    ),
  );
}

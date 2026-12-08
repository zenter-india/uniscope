import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/mentors_api.dart';
import '../../core/network/users_api.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import '../../state/auth_controller.dart' show UserRole;
import '../home/mentor_home_screen.dart' show mentorDashboardStatsProvider;
import 'impact/share_impact_screen.dart';

/// A local-only test bench for the sharing features (reached at
/// `/dev/share-test`, debug builds only). It has a pretend wallet with a
/// Withdraw button and the Share your impact screen, all using made-up numbers, so the
/// sharing UI can be tried without logging in or reaching the wallet API.
class ShareTestScreen extends StatelessWidget {
  const ShareTestScreen({super.key});

  static final _stats = MentorDashboardStats(
    todaysSessionsCount: 2,
    minutesConsultedToday: 24,
    todaysEarningsMinor: 24000,
    weeklyEarningsMinor: 120000,
    monthlyEarningsMinor: 480000,
    totalSessionsCount: 40,
    totalMinutesConsulted: 480,
    totalEarningsMinor: 1250000,
    studentsHelpedCount: 28,
    chatsCount: 256,
    rating: 4.8,
    reviewCount: 36,
    recentSessions: const [],
  );

  static const _profile = UserProfile(
    id: 'test-mentor',
    role: UserRole.mentor,
    displayName: 'Gentle Wolf',
    verificationStatus: 'VERIFIED',
    isActive: true,
    createdAt: '',
    uniqueId: 'M11260000001',
  );

  @override
  Widget build(BuildContext context) {
    // Fake data for the screens below, so nothing here calls the server.
    return ProviderScope(overrides: _overrides, child: const _Bench());
  }

  static final _overrides = [
    mentorDashboardStatsProvider.overrideWith((ref) async => _stats),
    myProfileProvider.overrideWith((ref) async => _profile),
  ];
}

/// Pushed screens live outside the scope above, so they get the same fake data.
Widget _withFakeData(Widget child) =>
    ProviderScope(overrides: ShareTestScreen._overrides, child: child);

class _Bench extends StatelessWidget {
  const _Bench();

  void _withdraw(BuildContext context) {
    // Same flow as the real wallet: after a payout is requested, the
    // "Share your impact" screen opens.
    showAppSnackBar(context, 'Payout requested (test)');
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => _withFakeData(const ShareImpactScreen())));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Share test (local only)')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              gradient: AppGradients.brand,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Wallet balance (pretend)',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 4),
                const Text(
                  '₹12,500',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                  ),
                  onPressed: () => _withdraw(context),
                  child: const Text('Withdraw (no server)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'Share',
            style: TextStyle(
              fontSize: AppFont.lg,
              fontWeight: AppFont.extraBold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _Row(
            icon: Icons.ios_share_rounded,
            label: 'Share your impact (Signature / Minimal / Dark / Photo)',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => _withFakeData(const ShareImpactScreen())),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(label)),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

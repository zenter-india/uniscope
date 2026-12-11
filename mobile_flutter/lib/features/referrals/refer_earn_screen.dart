import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import 'referral_widgets.dart';

/// UNI-43 — Profile → Refer & Earn. Same screen for both roles; only the
/// reward differs (aspirant 5 Uniminutes, mentor ₹50 into the wallet).
///
/// Four things, top to bottom: the share card (the one action that matters),
/// a one-line summary of what you've earned, your latest referrals, and the
/// explanation + rules folded away until wanted.
class ReferEarnScreen extends ConsumerStatefulWidget {
  const ReferEarnScreen({super.key});

  @override
  ConsumerState<ReferEarnScreen> createState() => _ReferEarnScreenState();
}

class _ReferEarnScreenState extends ConsumerState<ReferEarnScreen> {
  @override
  void initState() {
    super.initState();
    // Always show fresh numbers: the Home/Wallet card keeps an older copy
    // of the summary in memory (e.g. before a mentor was just approved).
    Future.microtask(() {
      ref.invalidate(referralsProvider);
      // Opening the page is what makes it "not new" any more.
      ref.read(referralNudgesProvider.notifier).markOpened();
    });
  }

  @override
  Widget build(BuildContext context) => const _ReferEarnView();
}

class _ReferEarnView extends ConsumerWidget {
  const _ReferEarnView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role =
        ref.watch(authControllerProvider).user?.role ?? UserRole.aspirant;
    final isMentor = role == UserRole.mentor;
    final summaryAsync = ref.watch(referralsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Refer and earn')),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Couldn't load your referrals."),
              TextButton(
                onPressed: () => ref.invalidate(referralsProvider),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
        data: (summary) {
          final code = summary.code;
          final link = summary.link ?? '';
          final recent = summary.entries.take(3).toList();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(referralsProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              children: [
                if (!summary.enabled)
                  const _PausedNote()
                else if (code == null)
                  const _NoCodeYet()
                else
                  _ShareCard(
                    reward: summary.rewardLabel,
                    isMentor: isMentor,
                    code: code,
                    onCopyCode: () => _copy(context, code, 'Code copied'),
                    onCopyLink: () => _copy(context, link, 'Link copied'),
                    onWhatsApp: () => _whatsApp(code, link),
                    onCopyMessage: () => _copy(
                      context,
                      _inviteMessage(code, link),
                      'Invite message copied',
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                _StatsCard(summary: summary),
                const SizedBox(height: AppSpacing.lg),
                _SectionHeader(
                  title: 'Recent',
                  action: summary.entries.isEmpty ? null : 'See all',
                  onAction: () => context.push('/profile/referrals/list'),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (recent.isEmpty)
                  const _EmptyRecent()
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    onTap: () => context.push('/profile/referrals/list'),
                    child: Column(
                      children: [
                        for (var i = 0; i < recent.length; i++)
                          _RecentRow(
                            entry: recent[i],
                            reward: summary.rewardLabel,
                            isLast: i == recent.length - 1,
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                if (summary.appliedCode != null) ...[
                  _AppliedCodeNote(
                    code: summary.appliedCode!,
                    name: summary.appliedReferrerName,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                _HowItWorks(
                  reward: summary.rewardLabel,
                  inRupees: summary.rewardInRupees,
                  mentorBonus: formatReferralAmount(summary.rewardMinor, true),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static void _copy(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    showAppSnackBar(context, message);
  }

  static String _inviteMessage(String code, String link) =>
      'Join me on Uniscope as a PG mentor and guide students about your college. '
      'Use my code $code when you sign up: $link';

  static void _whatsApp(String code, String link) {
    launchUrl(
      Uri.parse(
        'https://wa.me/?text=${Uri.encodeComponent(_inviteMessage(code, link))}',
      ),
      mode: LaunchMode.externalApplication,
    );
  }
}

/// The one card that matters: what you get, your code, and how to send it.
class _ShareCard extends StatelessWidget {
  const _ShareCard({
    required this.reward,
    required this.isMentor,
    required this.code,
    required this.onCopyCode,
    required this.onCopyLink,
    required this.onWhatsApp,
    required this.onCopyMessage,
  });
  final String reward;
  final bool isMentor;
  final String code;
  final VoidCallback onCopyCode;
  final VoidCallback onCopyLink;
  final VoidCallback onWhatsApp;
  final VoidCallback onCopyMessage;

  @override
  Widget build(BuildContext context) {
    const onGreen = TextStyle(
      fontSize: AppFont.sm,
      fontWeight: AppFont.semibold,
      color: Colors.white,
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: AppGradients.brand,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Invite a PG mentor, earn $reward',
                  style: const TextStyle(
                    fontSize: AppFont.lg,
                    fontWeight: AppFont.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'PG mentors only',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: AppFont.semibold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isMentor
                ? '$reward goes into your wallet when a PG mentor you invite is verified.'
                : '$reward when a PG mentor you invite is verified.',
            style: const TextStyle(fontSize: AppFont.xs, color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, 8, 4, 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your referral code',
                        style: TextStyle(
                          fontSize: AppFont.xs,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        code,
                        style: const TextStyle(
                          fontSize: AppFont.xl,
                          fontWeight: AppFont.bold,
                          letterSpacing: 1.4,
                          fontFamily: 'monospace',
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy code',
                  icon: const Icon(
                    Icons.copy_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  onPressed: onCopyCode,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ElevatedButton(
            onPressed: onWhatsApp,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primaryDark,
              elevation: 0,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              textStyle: const TextStyle(
                fontSize: AppFont.md,
                fontWeight: AppFont.bold,
              ),
            ),
            child: const Text('Share on WhatsApp'),
          ),
          const SizedBox(height: 2),
          // Two equal halves that shrink to fit, so the labels never overflow
          // on a narrow phone.
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: onCopyLink,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Copy link', maxLines: 1, style: onGreen),
                  ),
                ),
              ),
              Expanded(
                child: TextButton(
                  onPressed: onCopyMessage,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Copy message', maxLines: 1, style: onGreen),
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

/// What you've earned and how many people are in the pipeline, in one card.
class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.summary});
  final ReferralsSummary summary;

  @override
  Widget build(BuildContext context) {
    // All three numbers share one size. A unit ("Uniminutes") sits beside the
    // number, much smaller, so the long word no longer squeezes the figure.
    Widget stat(
      String label,
      String value, {
      String? unit,
      bool strong = false,
    }) => Expanded(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: AppFont.xl,
                      fontWeight: AppFont.semibold,
                      color: strong ? AppColors.primary : AppColors.textPrimary,
                    ),
                  ),
                  if (unit != null) ...[
                    const SizedBox(width: 4),
                    Text(
                      unit,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: AppFont.xs,
                        fontWeight: AppFont.bold,
                        color: strong
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: AppFont.xs,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
    const divider = SizedBox(
      height: 32,
      child: VerticalDivider(width: 1, color: AppColors.border),
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          if (summary.rewardInRupees)
            stat('Earned', summary.earnedLabel, strong: true)
          else
            stat(
              'Earned',
              '${summary.earnedMinor ~/ 1000}',
              unit: summary.earnedMinor ~/ 1000 == 1
                  ? 'Uniminute'
                  : 'Uniminutes',
              strong: true,
            ),
          divider,
          stat('Invited', '${summary.invitedCount}'),
          divider,
          stat('Waiting', '${summary.waitingCount}'),
        ],
      ),
    );
  }
}

/// Shown instead of the share card while an admin has paused Refer & Earn.
class _PausedNote extends StatelessWidget {
  const _PausedNote();
  @override
  Widget build(BuildContext context) => const AppCard(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.pause_circle_outline_rounded,
          color: AppColors.textSecondary,
        ),
        SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            'Refer and earn is paused right now. Mentors who already joined with your code still count, and their rewards still come through.',
            style: TextStyle(
              fontSize: AppFont.sm,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

class _NoCodeYet extends StatelessWidget {
  const _NoCodeYet();
  @override
  Widget build(BuildContext context) => const AppCard(
    child: Text(
      "Your referral code isn't ready yet. Finish your profile (pick a stream) and it will appear here.",
      style: TextStyle(fontSize: AppFont.sm, color: AppColors.textSecondary),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: AppFont.md,
            fontWeight: AppFont.bold,
          ),
        ),
      ),
      if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
    ],
  );
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({
    required this.entry,
    required this.reward,
    required this.isLast,
  });
  final ReferralEntry entry;
  final String reward;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          ReferralAvatar(alias: entry.alias, radius: 16),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.alias,
                  style: const TextStyle(fontWeight: AppFont.semibold),
                ),
                Text(
                  referralSubtitle(entry),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          ReferralStatusPill(entry: entry, reward: reward),
        ],
      ),
    );
  }
}

class _EmptyRecent extends StatelessWidget {
  const _EmptyRecent();
  @override
  Widget build(BuildContext context) => const AppCard(
    child: Text(
      'No one has joined with your code yet. Share it with a PG mentor you know to get started.',
      style: TextStyle(fontSize: AppFont.sm, color: AppColors.textSecondary),
    ),
  );
}

class _AppliedCodeNote extends StatelessWidget {
  const _AppliedCodeNote({required this.code, this.name});
  final String code;
  final String? name;
  @override
  Widget build(BuildContext context) => AppCard(
    child: Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: AppColors.success),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            'You joined with ${name ?? 'someone'}’s code ($code).',
            style: const TextStyle(fontSize: AppFont.sm),
          ),
        ),
      ],
    ),
  );
}

/// How it works, in three short steps, then the rules. Open by default, so
/// the steps are seen; it can be folded away.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks({
    required this.reward,
    required this.inRupees,
    required this.mentorBonus,
  });

  /// What the person who invites gets ("₹50", or "5 Uniminutes" for an
  /// aspirant), whether that is in rupees, and what the invited mentor gets.
  final String reward;
  final bool inRupees;
  final String mentorBonus;

  @override
  Widget build(BuildContext context) {
    final steps = [
      'Share your referral code with a PG mentor.',
      'Once the PG mentor joins with your referral code and gets verified with their profile.',
      inRupees
          ? 'You and the mentor both get $reward each.'
          : 'You get $reward and the mentor gets $mentorBonus.',
    ];
    final rules = [
      'Invites are for PG mentors only. Aspirants cannot join with a code.',
      'No reward is paid for a mentor who is not PG.',
      'The reward is paid once per mentor.',
      'Each mentor can use one code, added when signing up.',
      'You cannot use your own code, or the code of someone you invited.',
      'You only see the invited mentor’s alias, never their real name or number.',
    ];
    Widget line(String lead, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(lead, style: const TextStyle(fontSize: AppFont.sm)),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: AppFont.sm,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
    return AppCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          leading: const Icon(
            Icons.info_outline_rounded,
            color: AppColors.primary,
          ),
          title: const Text(
            'How it works and rules',
            style: TextStyle(fontSize: AppFont.md, fontWeight: AppFont.bold),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < steps.length; i++) line('${i + 1}.', steps[i]),
            const SizedBox(height: 4),
            const Text(
              'Rules',
              style: TextStyle(fontSize: AppFont.sm, fontWeight: AppFont.bold),
            ),
            const SizedBox(height: 6),
            for (final rule in rules) line('•', rule),
          ],
        ),
      ),
    );
  }
}

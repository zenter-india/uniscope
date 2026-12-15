import 'package:flutter/material.dart';

import '../../core/network/referrals_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';

/// UNI-43 — pieces shared by Refer & Earn and My referrals.

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "18 Nov".
String referralDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// Short status word + colours (tinted pill, dark text from the same family).
({String label, Color bg, Color fg}) referralStatusStyle(
  ReferralEntry e,
  String reward,
) {
  switch (e.status) {
    case ReferralStatus.rewarded:
      return (
        label: '$reward paid',
        bg: const Color(0xFFEAF3DE),
        fg: const Color(0xFF27500A),
      );
    case ReferralStatus.awaitingVerification:
      return e.idSentAt != null
          ? (
              label: 'Verifying',
              bg: const Color(0xFFFAEEDA),
              fg: const Color(0xFF633806),
            )
          : (
              label: 'ID not sent',
              bg: const Color(0xFFFAEEDA),
              fg: const Color(0xFF633806),
            );
    case ReferralStatus.onHold:
      return (
        label: 'On hold',
        bg: const Color(0xFFF1EFE8),
        fg: const Color(0xFF444441),
      );
    case ReferralStatus.limitReached:
      return (
        label: 'Monthly limit',
        bg: const Color(0xFFE6F1FB),
        fg: const Color(0xFF0C447C),
      );
    case ReferralStatus.notEligible:
      return (
        label: 'Not PG',
        bg: const Color(0xFFF1EFE8),
        fg: const Color(0xFF444441),
      );
    case ReferralStatus.cancelled:
      return (
        label: 'Cancelled',
        bg: const Color(0xFFFCEBEB),
        fg: const Color(0xFF791F1F),
      );
  }
}

class ReferralStatusPill extends StatelessWidget {
  const ReferralStatusPill({
    super.key,
    required this.entry,
    required this.reward,
  });
  final ReferralEntry entry;
  final String reward;

  @override
  Widget build(BuildContext context) {
    final s = referralStatusStyle(entry, reward);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: s.bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        s.label,
        style: TextStyle(
          fontSize: 11,
          color: s.fg,
          fontWeight: AppFont.semibold,
        ),
      ),
    );
  }
}

class ReferralAvatar extends StatelessWidget {
  const ReferralAvatar({super.key, required this.alias, this.radius = 18});
  final String alias;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: AppColors.primaryLight,
    child: Text(
      alias.isEmpty ? '?' : alias.characters.first.toUpperCase(),
      style: TextStyle(
        color: AppColors.primaryDark,
        fontWeight: AppFont.bold,
        fontSize: radius * 0.8,
      ),
    ),
  );
}

/// "Mentor · joined 18 Nov · paid 20 Nov".
String referralSubtitle(ReferralEntry e) {
  final role = e.inviteeRole == UserRole.mentor ? 'Mentor' : 'Aspirant';
  // A cancelled referral had its reward taken back, so it isn't "paid".
  final paid = e.rewardedAt != null && e.status == ReferralStatus.rewarded
      ? ' · paid ${referralDate(e.rewardedAt!)}'
      : '';
  return '$role · joined ${referralDate(e.joinedOn)}$paid';
}

/// Step-by-step tracker: Joined → Sent ID → Verified → Reward paid.
/// Capped / cancelled referrals say why. (Invites are for mentors only; an
/// old non-mentor entry just shows that there's no reward for it.)
class ReferralProgress extends StatelessWidget {
  const ReferralProgress({
    super.key,
    required this.entry,
    required this.reward,
  });
  final ReferralEntry entry;
  final String reward;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    if (e.status == ReferralStatus.cancelled ||
        e.status == ReferralStatus.limitReached ||
        e.status == ReferralStatus.notEligible) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Step(done: true, text: 'Joined with your code', when: e.joinedOn),
          if (e.status == ReferralStatus.notEligible)
            const _Step(done: true, text: 'Verified by Uniscope'),
          _Step(
            done: false,
            text: switch (e.status) {
              ReferralStatus.notEligible =>
                'This mentor is not a PG mentor, so there is no reward for this one.',
              ReferralStatus.cancelled =>
                "This referral didn't meet the rules, so there's no reward.",
              _ =>
                "You'd already reached this month's reward limit, so this one isn't paid.",
            },
            isLast: true,
          ),
        ],
      );
    }
    if (e.inviteeRole != UserRole.mentor) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Step(done: true, text: 'Joined with your code', when: e.joinedOn),
          const _Step(
            done: false,
            text:
                'Invites are for mentors only, so there is no reward for this one.',
            isLast: true,
          ),
        ],
      );
    }
    final paid = e.status == ReferralStatus.rewarded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Step(done: true, text: 'Joined with your code', when: e.joinedOn),
        _Step(
          done: e.idSentAt != null || e.verified,
          text: 'Sent college ID',
          when: e.idSentAt,
        ),
        _Step(done: e.verified || paid, text: 'Verified by Uniscope'),
        _Step(
          done: paid,
          text: paid ? '$reward added to your wallet' : 'You get $reward',
          when: e.rewardedAt,
          isLast: true,
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.done,
    required this.text,
    this.when,
    this.isLast = false,
  });
  final bool done;
  final String text;
  final DateTime? when;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = done ? AppColors.primary : AppColors.border;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: done ? AppColors.primary : AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 2),
                  ),
                  child: done
                      ? const Icon(Icons.check, size: 8, color: Colors.white)
                      : null,
                ),
                if (!isLast) Expanded(child: Container(width: 2, color: color)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: AppFont.sm,
                        color: done
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
                  if (when != null && done)
                    Text(
                      referralDate(when!),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

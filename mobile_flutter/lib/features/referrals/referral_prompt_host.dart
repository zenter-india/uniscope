import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../calls/call_overlay.dart' show CallOverlayController;
import '../home/feed/home_walkthrough.dart' show HomeTour, homeWalkthroughKey;

/// UNI-43 — invisible widget mounted in the shell. About ten seconds after
/// the app opens it does at most one of two things:
///
///  * if someone the user invited was just paid, congratulates them
///    ("You earned ₹50!");
///  * otherwise, if they have never looked at Refer & Earn and haven't
///    invited anyone, shows a short "Earn ₹50 for every PG mentor you invite"
///    prompt — once only, ever.
///
/// It waits for the screen to be free (never over a live call, another popup,
/// or a page the user has opened) and never blocks anything. A new user is
/// shown the Home tour first: the prompt waits until the tour has finished (or
/// been skipped) and then comes a moment later, so the two never overlap.
class ReferralPromptHost extends ConsumerStatefulWidget {
  const ReferralPromptHost({
    super.key,
    // Long enough for the phone's own "allow notifications" question, which
    // appears right after sign-in, to be answered first.
    this.delay = const Duration(seconds: 10),
    this.tourWait = const Duration(seconds: 90),
  });

  /// How long after opening before anything may appear. Short in tests.
  final Duration delay;

  /// The longest the prompt waits for a tour that has not started yet (say the
  /// person never reached Home) before it stops waiting. Short in tests.
  final Duration tourWait;

  @override
  ConsumerState<ReferralPromptHost> createState() => _ReferralPromptHostState();
}

class _ReferralPromptHostState extends ConsumerState<ReferralPromptHost> {
  Timer? _timer;
  Timer? _recheck;
  bool _ready = false;
  bool _showing = false;
  bool _checking = false;
  bool _tourStarted = false;
  bool _gaveUpOnTour = false;
  bool _pauseAfterTour = false;
  Timer? _tourTimer;
  Timer? _pauseTimer;

  @override
  void initState() {
    super.initState();
    HomeTour.instance.running.addListener(_onTourChanged);
    _tourTimer = Timer(widget.tourWait, () => _gaveUpOnTour = true);
    // Someone who has just finished the profile steps sees the prompt after a
    // couple of seconds; everyone else after the normal delay.
    var delay = widget.delay;
    if (ref.read(referralJustOnboardedProvider)) {
      if (kPromptDelayAfterOnboarding < delay)
        delay = kPromptDelayAfterOnboarding;
      Future.microtask(() {
        if (!mounted) return;
        // Fresh numbers: the summary must include the code they were just given.
        ref.invalidate(referralsProvider);
        ref.read(referralJustOnboardedProvider.notifier).clear();
      });
    }
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(() => _ready = true);
      // If a page or a call was in the way at that moment, try again every few
      // seconds. It still shows at most once, and only on the plain tab screen.
      _recheck = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!mounted) return;
        final s = ref.read(referralsProvider).asData?.value;
        if (s != null) _maybeShow(ref.read(referralNudgesProvider), s);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recheck?.cancel();
    _tourTimer?.cancel();
    _pauseTimer?.cancel();
    HomeTour.instance.running.removeListener(_onTourChanged);
    super.dispose();
  }

  /// A moment between the tour closing and the prompt opening.
  static const _afterTour = Duration(milliseconds: 1500);

  void _onTourChanged() {
    if (HomeTour.instance.running.value) {
      _tourStarted = true;
      _pauseAfterTour = false;
      _pauseTimer?.cancel();
      return;
    }
    // The tour just closed: let the screen settle, then try again.
    _pauseAfterTour = true;
    _pauseTimer?.cancel();
    _pauseTimer = Timer(_afterTour, () {
      _pauseAfterTour = false;
      if (!mounted) return;
      final s = ref.read(referralsProvider).asData?.value;
      if (s != null) _maybeShow(ref.read(referralNudgesProvider), s);
    });
  }

  /// False while the Home tour is on screen, has not started yet for someone
  /// who has not seen it, or only just closed.
  Future<bool> _tourIsOver() async {
    final tour = HomeTour.instance;
    if (tour.running.value || _pauseAfterTour) return false;
    if (_tourStarted) return true;
    final id = ref.read(authControllerProvider).user?.id;
    if (id == null) return false;
    try {
      final key = homeWalkthroughKey(id);
      _tourStarted =
          await ref.read(secureStorageProvider).read(key: key) == '1';
    } catch (_) {
      // Storage unavailable: the tour skips itself too, so do not wait for it.
      _tourStarted = true;
    }
    // The tour marks itself seen as it starts, so a seen flag can mean it is
    // running right now.
    if (_tourStarted) return !tour.running.value && !_pauseAfterTour;
    // Not shown yet. Wait for it, but not forever.
    return _gaveUpOnTour;
  }

  Future<void> _maybeShow(ReferralNudgeState nudges, ReferralsSummary s) async {
    if (!_ready || _showing || _checking || !mounted || !nudges.loaded) return;
    _checking = true;
    final tourOver = await _tourIsOver();
    _checking = false;
    if (!tourOver || !mounted || _showing) return;
    // Only on the plain tab screen: not over a call, a dialog, or a page the
    // user has pushed on top.
    if (CallOverlayController.instance.isActive) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;

    final notifier = ref.read(referralNudgesProvider.notifier);
    final paid = newlyPaidReferrals(nudges, s);
    if (nudges.seenRewarded == null) {
      notifier.setSeenRewarded(s.rewardedCount);
    }
    if (paid > 0) {
      _showing = true;
      notifier.setSeenRewarded(s.rewardedCount);
      final again = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (_) => _EarnedDialog(
          amount: formatReferralAmount(paid * s.rewardMinor, s.rewardInRupees),
          count: paid,
        ),
      );
      _showing = false;
      if (again == true && mounted) context.push('/profile/referrals');
      return;
    }
    if (shouldShowInvitePrompt(nudges, s)) {
      _showing = true;
      notifier.recordPromptShown();
      final go = await showModalBottomSheet<bool>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _InviteSheet(reward: s.rewardLabel),
      );
      _showing = false;
      if (go == true && mounted) context.push('/profile/referrals');
    }
  }

  @override
  Widget build(BuildContext context) {
    final nudges = ref.watch(referralNudgesProvider);
    final summary = ref.watch(referralsProvider).asData?.value;
    if (summary != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeShow(nudges, summary);
      });
    }
    return const SizedBox.shrink();
  }
}

class _InviteSheet extends StatelessWidget {
  const _InviteSheet({required this.reward});
  final String reward;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                gradient: AppGradients.brand,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Column(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.card_giftcard_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'NEW · REFER AND EARN',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.2,
                      fontWeight: AppFont.bold,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Earn $reward for every PG mentor you invite',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: AppFont.xl,
                      fontWeight: AppFont.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Share your code with a PG mentor you know. When Uniscope verifies them, you both get a reward in your wallets.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppFont.sm,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Step(n: '1', text: 'Share your code'),
                      const _Step(n: '2', text: 'They join and get verified'),
                      _Step(n: '3', text: '$reward in your wallet'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Invite now'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Maybe later'),
            ),
          ],
        ),
      ),
    );
  }
}

/// One numbered step in the invite prompt's "how it works" row.
class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});
  final String n;
  final String text;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Text(
            n,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: AppFont.bold,
              color: AppColors.primaryDark,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 3,
            style: TextStyle(
              fontSize: 11,
              height: 1.25,
              color: Colors.white.withValues(alpha: 0.95),
            ),
          ),
        ),
      ],
    ),
  );
}

class _EarnedDialog extends StatelessWidget {
  const _EarnedDialog({required this.amount, required this.count});
  final String amount;
  final int count;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: Container(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(
          color: AppColors.primaryLight,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Text('🎉', style: TextStyle(fontSize: 28)),
      ),
      title: Text('You earned $amount!', textAlign: TextAlign.center),
      content: Text(
        count == 1
            ? 'A mentor you invited just got verified. The reward is in your wallet.'
            : '$count mentors you invited just got verified. The rewards are in your wallet.',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Invite another mentor'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

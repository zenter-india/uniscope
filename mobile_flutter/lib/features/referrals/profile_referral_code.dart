import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/pending_referral.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/app_widgets.dart';

/// UNI-43 — "Referral code" in a mentor's Profile (Edit profile), like the UPI
/// ID: if the mentor skipped the code at sign-up they can add one here, once.
/// After it is saved it shows who invited them and can't be changed.
///
/// Shows nothing for aspirants (invites are for mentors) or while Refer and
/// earn is paused and no code has been added.
class ProfileReferralCode extends ConsumerStatefulWidget {
  const ProfileReferralCode({super.key});

  @override
  ConsumerState<ProfileReferralCode> createState() =>
      _ProfileReferralCodeState();
}

class _ProfileReferralCodeState extends ConsumerState<ProfileReferralCode> {
  final _controller = TextEditingController();
  String? _error;
  String? _referrerName;
  bool _saving = false;
  int _checkSeq = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onChanged(String value) async {
    final code = normalizeReferralCode(value);
    // A pasted link or message: show just the code that was pulled out.
    if (code.length == 12 && value.trim().length > 12) {
      _controller.value = TextEditingValue(
        text: code,
        selection: const TextSelection.collapsed(offset: 12),
      );
    }
    final seq = ++_checkSeq;
    setState(() {
      _error = null;
      _referrerName = null;
    });
    if (code.length != 12) return;
    try {
      final name = await ref.read(referralsApiProvider).check(code);
      if (mounted && seq == _checkSeq) setState(() => _referrerName = name);
    } on ReferralException catch (e) {
      if (mounted && seq == _checkSeq) setState(() => _error = e.message);
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    _controller.text = normalizeReferralCode(text);
    _onChanged(_controller.text);
  }

  Future<void> _save() async {
    final code = normalizeReferralCode(_controller.text);
    if (code.length != 12) {
      setState(() => _error = 'Enter the full code, like M11260000001.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add this code?'),
        content: Text(
          _referrerName == null
              ? 'Code $code can only be added once and can\'t be changed afterwards.'
              : 'You were invited by $_referrerName ($code). A code can only be added once and can\'t be changed afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add code'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(referralsApiProvider).apply(code);
      ref.read(pendingReferralProvider.notifier).clear();
      ref.invalidate(referralsProvider);
      if (mounted) showAppSnackBar(context, 'Referral code added');
    } on ReferralException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(referralsProvider).asData?.value;
    if (summary == null) return const SizedBox.shrink();

    if (summary.appliedCode != null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: AppCard(
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: AppColors.success),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Referral code',
                      style: TextStyle(
                        fontSize: AppFont.sm,
                        fontWeight: AppFont.semibold,
                      ),
                    ),
                    Text(
                      'Invited by ${summary.appliedReferrerName ?? 'someone'} (${summary.appliedCode})',
                      style: const TextStyle(
                        fontSize: AppFont.xs,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!summary.canAddCode) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.md),
        const Text(
          'Referral code',
          style: TextStyle(fontSize: AppFont.sm, fontWeight: AppFont.semibold),
        ),
        const SizedBox(height: AppSpacing.xs),
        TextField(
          controller: _controller,
          textCapitalization: TextCapitalization.characters,
          onChanged: _onChanged,
          style: const TextStyle(
            fontSize: AppFont.md,
            letterSpacing: 1.2,
            fontFamily: 'monospace',
          ),
          decoration: InputDecoration(
            hintText: 'M11260000001',
            errorText: _error,
            errorMaxLines: 3,
            suffixIcon: TextButton(onPressed: _paste, child: const Text('Paste')),
          ),
        ),
        if (_referrerName != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Invited by $_referrerName',
            style: const TextStyle(
              fontSize: AppFont.xs,
              color: AppColors.primaryDark,
              fontWeight: AppFont.semibold,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Were you invited by someone? Add their code so they get their '
          'reward. You can add it once, and it can\'t be changed.',
          style: TextStyle(fontSize: AppFont.xs, color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Add code'),
          ),
        ),
      ],
    );
  }
}

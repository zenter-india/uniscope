import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart';
import '../../core/referrals/pending_referral.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/primary_button.dart';

/// UNI-43 sign-up step: "Were you invited by someone?" — shown after Your
/// Role and before profile setup. Optional; Skip goes straight on.
///
/// Later (Phase 5) the code is pre-filled from the referral link on Android
/// (install referrer). On iPhone the user copied the code on the website, so
/// "Paste" fills it from the clipboard.
class InviteCodeScreen extends ConsumerStatefulWidget {
  const InviteCodeScreen({super.key});

  @override
  ConsumerState<InviteCodeScreen> createState() => _InviteCodeScreenState();
}

class _InviteCodeScreenState extends ConsumerState<InviteCodeScreen> {
  final _controller = TextEditingController();
  String? _error;
  String? _referrerName;

  @override
  void initState() {
    super.initState();
    // A code that arrived via a referral link / Play install fills the field.
    ref.listenManual<String?>(pendingReferralProvider, (_, code) {
      if (code != null && _controller.text.trim().isEmpty) {
        _controller.text = code;
        _onChanged(code);
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int _checkSeq = 0;
  bool _saving = false;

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
    // Show who invited them as soon as a full code is typed.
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
    // Pull a code out of a pasted message or link if needed.
    final match = RegExp(r'[AaMm]\d{11}').firstMatch(text);
    _controller.text =
        match?.group(0)?.toUpperCase() ?? normalizeReferralCode(text);
    _onChanged(_controller.text);
  }

  Future<void> _continue() async {
    if (_controller.text.trim().isEmpty) {
      _skip();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(referralsApiProvider).apply(_controller.text);
      // Not awaited: storage cleanup must never hold up the screen.
      ref.read(pendingReferralProvider.notifier).clear();
      if (!mounted) return;
      context.go('/profile-setup');
    } on ReferralException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _skip() => context.go('/profile-setup');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Invite code')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.card_giftcard_rounded,
                size: 48,
                color: AppColors.primary,
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Were you invited by someone?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFont.xl,
                  fontWeight: AppFont.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Enter their code and you both get ₹50 once you are verified as a PG mentor. A code can only be added now, while you sign up.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFont.sm,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _controller,
                textCapitalization: TextCapitalization.characters,
                onChanged: _onChanged,
                onSubmitted: (_) => _continue(),
                style: const TextStyle(
                  fontSize: AppFont.lg,
                  letterSpacing: 1.2,
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  hintText: 'M11260000001',
                  errorText: _error,
                  errorMaxLines: 3,
                  suffixIcon: TextButton(
                    onPressed: _paste,
                    child: const Text('Paste'),
                  ),
                ),
              ),
              if (_referrerName != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.primaryDark,
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Invited by $_referrerName',
                          style: const TextStyle(color: AppColors.primaryDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              PrimaryButton(
                label: 'Continue',
                loading: _saving,
                onPressed: _continue,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: _skip,
                child: const Text("Skip, I don't have a code"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth_controller.dart';
import '../network/referrals_api.dart';

/// UNI-43 — what this phone has already told this user about Refer & Earn, so
/// the nudges that make it noticeable (the "NEW" tag, the invite prompt, the
/// "you earned" celebration) stay helpful instead of nagging.
///
/// Kept per user in secure storage, so two people sharing a phone each get
/// their own history, and it survives the app being closed.
class ReferralNudgeState {
  const ReferralNudgeState({
    this.loaded = false,
    this.openedScreen = false,
    this.promptsShown = 0,
    this.lastPromptAt,
    this.seenRewarded,
  });

  /// False until the saved history has been read. Nothing is shown before then.
  final bool loaded;

  /// The user has opened Refer & Earn at least once, so it's no longer "new".
  final bool openedScreen;

  /// How many times the invite prompt has been shown.
  final int promptsShown;
  final DateTime? lastPromptAt;

  /// How many paid referrals the user has already been congratulated for.
  /// Null = never recorded (the first time, the current count is just noted).
  final int? seenRewarded;

  ReferralNudgeState copyWith({
    bool? loaded,
    bool? openedScreen,
    int? promptsShown,
    DateTime? lastPromptAt,
    int? seenRewarded,
  }) => ReferralNudgeState(
    loaded: loaded ?? this.loaded,
    openedScreen: openedScreen ?? this.openedScreen,
    promptsShown: promptsShown ?? this.promptsShown,
    lastPromptAt: lastPromptAt ?? this.lastPromptAt,
    seenRewarded: seenRewarded ?? this.seenRewarded,
  );

  Map<String, dynamic> toJson() => {
    'opened': openedScreen,
    'prompts': promptsShown,
    'lastPrompt': lastPromptAt?.toIso8601String(),
    'seenRewarded': seenRewarded,
  };

  factory ReferralNudgeState.fromJson(Map<String, dynamic> j) =>
      ReferralNudgeState(
        loaded: true,
        openedScreen: j['opened'] == true,
        promptsShown: (j['prompts'] as num?)?.toInt() ?? 0,
        lastPromptAt: DateTime.tryParse(j['lastPrompt'] as String? ?? ''),
        seenRewarded: (j['seenRewarded'] as num?)?.toInt(),
      );
}

/// True from the moment someone finishes the sign-up profile steps. The Home
/// screen then shows the invite prompt a couple of seconds later instead of
/// waiting the usual ten, because their referral code only exists once the
/// profile steps are saved.
class ReferralJustOnboarded extends Notifier<bool> {
  @override
  bool build() => false;
  void mark() => state = true;
  void clear() => state = false;
}

final referralJustOnboardedProvider =
    NotifierProvider<ReferralJustOnboarded, bool>(ReferralJustOnboarded.new);

/// How long after finishing the profile steps the invite prompt may appear.
const Duration kPromptDelayAfterOnboarding = Duration(seconds: 2);

/// The invite prompt is shown just once per user, ever.
const int kMaxInvitePrompts = 1;
const Duration kInvitePromptGap = Duration(days: 3);

/// Whether to open the "Earn ₹50 for every mentor you invite" prompt now.
/// Only for someone who has a code to share, has not invited anyone yet, has
/// never opened Refer & Earn, and hasn't been asked too often or too recently.
bool shouldShowInvitePrompt(
  ReferralNudgeState n,
  ReferralsSummary s, {
  DateTime? now,
}) {
  if (!n.loaded || !s.enabled || s.code == null) return false;
  if (s.invitedCount > 0 || n.openedScreen) return false;
  if (n.promptsShown >= kMaxInvitePrompts) return false;
  final last = n.lastPromptAt;
  if (last != null && (now ?? DateTime.now()).difference(last) < kInvitePromptGap) {
    return false;
  }
  return true;
}

/// How many referrals were paid since the user last saw one (0 if none, or if
/// this is the first time we have looked and there is nothing to compare to).
int newlyPaidReferrals(ReferralNudgeState n, ReferralsSummary s) {
  final seen = n.seenRewarded;
  if (!n.loaded || seen == null) return 0;
  final diff = s.rewardedCount - seen;
  return diff > 0 ? diff : 0;
}

class ReferralNudges extends Notifier<ReferralNudgeState> {
  String? _userId;

  @override
  ReferralNudgeState build() {
    _userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final id = _userId;
    if (id != null) _load(id);
    return const ReferralNudgeState();
  }

  String get _key => 'referral_nudges_$_userId';

  Future<void> _load(String id) async {
    ReferralNudgeState loaded = const ReferralNudgeState(loaded: true);
    try {
      final raw = await ref
          .read(secureStorageProvider)
          .read(key: 'referral_nudges_$id');
      if (raw != null) {
        loaded = ReferralNudgeState.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      // Storage unavailable — behave as if nothing has been shown yet.
    }
    if (_userId == id) state = loaded;
  }

  Future<void> _save() async {
    if (_userId == null) return;
    try {
      await ref
          .read(secureStorageProvider)
          .write(key: _key, value: jsonEncode(state.toJson()));
    } catch (_) {}
  }

  /// The user opened Refer & Earn: it's no longer new.
  void markOpened() {
    if (state.openedScreen) return;
    state = state.copyWith(openedScreen: true);
    _save();
  }

  void recordPromptShown() {
    state = state.copyWith(
      promptsShown: state.promptsShown + 1,
      lastPromptAt: DateTime.now(),
    );
    _save();
  }

  void setSeenRewarded(int count) {
    if (state.seenRewarded == count) return;
    state = state.copyWith(seenRewarded: count);
    _save();
  }
}

final referralNudgesProvider =
    NotifierProvider<ReferralNudges, ReferralNudgeState>(ReferralNudges.new);

/// True while Refer & Earn is live for this user and they haven't opened it
/// yet: drives the "NEW" tag on the Profile row and the dot on the Profile tab.
final referralIsNewProvider = Provider<bool>((ref) {
  final n = ref.watch(referralNudgesProvider);
  final s = ref.watch(referralsProvider).asData?.value;
  return n.loaded && !n.openedScreen && s != null && s.enabled;
});

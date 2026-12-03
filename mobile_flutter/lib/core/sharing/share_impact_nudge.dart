import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth_controller.dart';

/// UNI-42 — whether this mentor has opened "Share your impact" yet, so the
/// "NEW" tag on its Profile row (and the dot on the Profile tab) show only the
/// first time, like Refer and earn.
///
/// Kept per user in secure storage, so two people sharing a phone each get
/// their own history and it survives the app being closed.
class ShareImpactNudgeState {
  const ShareImpactNudgeState({this.loaded = false, this.opened = false});

  /// False until the saved history has been read. Nothing is shown before then.
  final bool loaded;

  /// The mentor has opened Share your impact at least once.
  final bool opened;
}

class ShareImpactNudge extends Notifier<ShareImpactNudgeState> {
  String? _userId;

  @override
  ShareImpactNudgeState build() {
    _userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final id = _userId;
    if (id != null) _load(id);
    return const ShareImpactNudgeState();
  }

  static String _key(String id) => 'share_impact_opened_$id';

  Future<void> _load(String id) async {
    var opened = false;
    try {
      opened = await ref.read(secureStorageProvider).read(key: _key(id)) == '1';
    } catch (_) {
      // Storage unavailable — behave as if it has not been opened yet.
    }
    if (_userId == id) {
      state = ShareImpactNudgeState(loaded: true, opened: opened);
    }
  }

  /// The mentor opened Share your impact: it is no longer new.
  void markOpened() {
    if (state.opened) return;
    state = const ShareImpactNudgeState(loaded: true, opened: true);
    final id = _userId;
    if (id == null) return;
    ref
        .read(secureStorageProvider)
        .write(key: _key(id), value: '1')
        .catchError((_) {});
  }
}

final shareImpactNudgeProvider =
    NotifierProvider<ShareImpactNudge, ShareImpactNudgeState>(
      ShareImpactNudge.new,
    );

/// True for a mentor who has not opened Share your impact yet: drives the "NEW"
/// tag on the Profile row and the dot on the Profile tab.
final shareImpactIsNewProvider = Provider<bool>((ref) {
  final n = ref.watch(shareImpactNudgeProvider);
  final isMentor = ref.watch(
    authControllerProvider.select((s) => s.user?.role == UserRole.mentor),
  );
  return isMentor && n.loaded && !n.opened;
});

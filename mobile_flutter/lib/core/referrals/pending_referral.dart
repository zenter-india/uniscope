import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../state/auth_controller.dart';

/// UNI-43 Phase 4 — a referral code that reached the app from outside, so
/// the sign-up "Invite code" step (or the "Got an invite code?" box) can be
/// pre-filled instead of typed:
///
///  * a tapped link `https://uniscope.in/r/CODE` that opened the app
///    (Android App Links / iOS Universal Links — needs the app installed);
///  * on Android, the Play Store install referrer: the website's Play link
///    carries `referrer=uniscope_ref=CODE`, which Google Play hands to the
///    app once, after install.
///
/// Kept in secure storage so it survives the app being closed between
/// install and finishing sign-up.

final _codePattern = RegExp(r'^[AM]\d{11}$');
const _storageKey = 'pending_referral_code';
const _installReferrerCheckedKey = 'install_referrer_checked';

/// Pulls a code out of `https://uniscope.in/r/CODE` (or www.), else null.
String? referralCodeFromUri(Uri uri) {
  final host = uri.host.toLowerCase();
  if (host != 'uniscope.in' && host != 'www.uniscope.in') return null;
  final segs = uri.pathSegments;
  if (segs.length < 2 || segs[0] != 'r') return null;
  final code = segs[1].replaceAll(RegExp(r'\s'), '').toUpperCase();
  return _codePattern.hasMatch(code) ? code : null;
}

/// The post a shared link points at: `https://uniscope.in/r/CODE?post=ID`.
String? postIdFromUri(Uri uri) {
  final host = uri.host.toLowerCase();
  if (host != 'uniscope.in' && host != 'www.uniscope.in') return null;
  final id = uri.queryParameters['post'] ?? '';
  return RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(id) ? id : null;
}

/// Pulls a code out of a Play install-referrer string `uniscope_ref=CODE`.
String? referralCodeFromInstallReferrer(String? referrer) {
  if (referrer == null || referrer.isEmpty) return null;
  final params = Uri.splitQueryString(Uri.decodeComponent(referrer));
  final code = (params['uniscope_ref'] ?? '').toUpperCase();
  return _codePattern.hasMatch(code) ? code : null;
}

class PendingReferralController extends Notifier<String?> {
  @override
  String? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    try {
      final saved = await ref
          .read(secureStorageProvider)
          .read(key: _storageKey);
      if (saved != null && state == null && _codePattern.hasMatch(saved)) {
        state = saved;
      }
    } catch (_) {
      // Storage unavailable (e.g. some web builds) — the in-memory value
      // still works for this session.
    }
  }

  Future<void> set(String code) async {
    state = code;
    try {
      await ref
          .read(secureStorageProvider)
          .write(key: _storageKey, value: code);
    } catch (_) {}
  }

  /// Called once the code has been applied (or it can no longer be used).
  Future<void> clear() async {
    state = null;
    try {
      await ref.read(secureStorageProvider).delete(key: _storageKey);
    } catch (_) {}
  }
}

final pendingReferralProvider =
    NotifierProvider<PendingReferralController, String?>(
      PendingReferralController.new,
    );

/// Starts listening for referral links and (Android, first launch only)
/// reads the Play install referrer. [onCode] runs whenever a code arrives
/// (the caller stores it in [pendingReferralProvider] and navigates).
class ReferralLinkListener {
  ReferralLinkListener({
    required this.storage,
    required this.onCode,
    this.onPost,
  });

  final FlutterSecureStorage storage;
  final void Function(String code) onCode;

  /// A shared post link was opened: the post id, and the sharer's code if any.
  final void Function(String postId, String? code)? onPost;
  StreamSubscription<Uri>? _sub;

  /// Android: hand-rolled channel in MainActivity.kt (this project's Android
  /// toolchain doesn't reliably bind plugin channels — see MainActivity's
  /// header comment). iOS: the app_links plugin.
  static const _android = MethodChannel('uniscope/referral');

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  Future<void> start() async {
    if (kIsWeb) return; // Links are handled by the website itself.
    if (_isAndroid) {
      await _startAndroid();
    } else {
      await _startIos();
    }
  }

  Future<void> _startAndroid() async {
    _android.setMethodCallHandler((call) async {
      if (call.method == 'onLink' && call.arguments is String) {
        _handleLink(call.arguments as String);
      }
    });
    try {
      final initial = await _android.invokeMethod<String>('getInitialLink');
      if (initial != null) _handleLink(initial);
    } catch (e) {
      debugPrint('[referral] initial link unavailable: $e');
    }
    await _checkInstallReferrer();
  }

  Future<void> _startIos() async {
    try {
      final links = AppLinks();
      final initial = await links.getInitialLink();
      if (initial != null) _handleUri(initial);
      _sub = links.uriLinkStream.listen(_handleUri, onError: (_) {});
    } catch (e) {
      debugPrint('[referral] link listener unavailable: $e');
    }
  }

  void _handleLink(String link) {
    final uri = Uri.tryParse(link);
    if (uri != null) _handleUri(uri);
  }

  void _handleUri(Uri uri) {
    final code = referralCodeFromUri(uri);
    final post = postIdFromUri(uri);
    if (post != null && onPost != null) {
      onPost!(post, code);
    } else {
      _handle(code);
    }
  }

  Future<void> _checkInstallReferrer() async {
    try {
      // The referrer never changes after install — only ask once.
      if (await storage.read(key: _installReferrerCheckedKey) == 'yes') return;
      final referrer = await _android.invokeMethod<String>(
        'getInstallReferrer',
      );
      await storage.write(key: _installReferrerCheckedKey, value: 'yes');
      _handle(referralCodeFromInstallReferrer(referrer));
    } catch (e) {
      // Not installed from Play (debug builds, sideloads) — nothing to read.
      debugPrint('[referral] install referrer unavailable: $e');
    }
  }

  void _handle(String? code) {
    if (code != null) onCode(code);
  }

  void dispose() {
    _sub?.cancel();
    if (_isAndroid) _android.setMethodCallHandler(null);
  }
}

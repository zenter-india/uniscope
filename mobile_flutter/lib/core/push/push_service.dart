import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/calls/call_overlay.dart'
    show CallOverlayController, CallPresence;
import '../../router/app_router.dart';
import '../../features/sessions/session_list_screen.dart'
    show sessionsListProvider;
import '../../state/auth_controller.dart' show UserRole, authControllerProvider;
import '../network/sessions_api.dart'
    show Session, SessionKind, sessionsApiProvider;
import '../network/users_api.dart';

/// Must be a top-level (or static) function — the Firebase plugin invokes
/// this in a separate isolate when a push arrives while the app is
/// terminated/backgrounded. Keep it minimal; there's no BuildContext or
/// Riverpod container available here.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // In-app notifications are already durable server-side (see the
  // `notifications` module). A push that still carries a `notification` block
  // (iOS, or an Android push from before the backend's data-only switch) is
  // drawn by the system itself — nothing to do. An Android DATA-ONLY push is
  // ours to draw: we do it here, with a max-importance channel and a
  // full-screen intent so the screen turns on and the alert shows even when
  // the phone is locked / the screen is off.
  if (!Platform.isAndroid || message.notification != null) return;
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await _resolveChannels(android);
  await _showAndroidNotification(plugin, message);
}

/// Android freezes a notification channel's importance/sound at creation, and
/// only the user can change it afterwards (some phones, e.g. Xiaomi, create it
/// with sound off). So channels are versioned (`uniscope_alerts_v2`, `_v3`, …):
/// when a channel turns out silent we can only fix that by creating the next
/// version. The highest existing version is the one in use.
const _alertsBase = 'uniscope_alerts_v';
const _callsBase = 'uniscope_calls_v';
const _firstChannelVersion = 2;

/// Ids currently in use. Set by [_resolveChannels] (in whichever isolate is
/// showing the notification).
String _alertsChannelId = '$_alertsBase$_firstChannelVersion';
String _callsChannelId = '$_callsBase$_firstChannelVersion';

/// The default Android notification channel — session updates, messages,
/// reminders. `Importance.max` makes it a heads-up with sound that may also
/// turn the screen on.
AndroidNotificationChannel _alertsChannel(int version) =>
    AndroidNotificationChannel(
      '$_alertsBase$version',
      'Uniscope',
      description: 'Session updates, messages and reminders.',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

AndroidNotificationChannel _callsChannel(int version) =>
    AndroidNotificationChannel(
      '$_callsBase$version',
      'Calls',
      description: 'Incoming call requests and call reminders.',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    );

int _highestVersion(List<AndroidNotificationChannel> all, String base) {
  var best = 0;
  for (final c in all) {
    if (!c.id.startsWith(base)) continue;
    final v = int.tryParse(c.id.substring(base.length)) ?? 0;
    if (v > best) best = v;
  }
  return best;
}

/// Picks (creating if missing) the channel versions to use. Safe to call from
/// the background isolate. Returns the channels as the system currently has them.
Future<List<AndroidNotificationChannel>> _resolveChannels(
  AndroidFlutterLocalNotificationsPlugin? android,
) async {
  if (android == null) return const [];
  var all = await android.getNotificationChannels() ?? const [];
  var a = _highestVersion(all, _alertsBase);
  var c = _highestVersion(all, _callsBase);
  if (a == 0) {
    a = _firstChannelVersion;
    await android.createNotificationChannel(_alertsChannel(a));
  }
  if (c == 0) {
    c = _firstChannelVersion;
    await android.createNotificationChannel(_callsChannel(c));
  }
  _alertsChannelId = '$_alertsBase$a';
  _callsChannelId = '$_callsBase$c';
  all = await android.getNotificationChannels() ?? const [];
  return all;
}

/// A channel that can actually make noise and pop up: high importance with a
/// sound. (Importance.high or above; `playSound` is false when the system's
/// "Allow playing sound" is off.)
bool _channelHealthy(List<AndroidNotificationChannel> all, String id) {
  for (final c in all) {
    if (c.id != id) continue;
    return c.importance.value >= Importance.high.value && c.playSound != false;
  }
  return false;
}

/// Notification `type`s (from the FCM data payload) that are about a call and
/// should ring rather than ding.
bool _isCallType(Object? type) =>
    type == 'SESSION_REQUEST' ||
    type == 'SESSION_ACCEPTED' ||
    type == 'SESSION_STARTING';

/// Accept/Decline action ids on a `SESSION_REQUEST` notification — the
/// mentor's side only (an aspirant never gets a `SESSION_REQUEST`). Both use
/// `showsUserInterface: true`: a real "decline without ever opening the app"
/// would need the plugin's background isolate to reach the backend, but that
/// isolate's `FlutterEngine` (see `ActionBroadcastReceiver.java` in the
/// installed `flutter_local_notifications` package) is created with no
/// plugin registration at all, so `flutter_secure_storage` — the only place
/// the access token lives — would silently fail to read it there. Both
/// actions foreground the app instead (same proven mechanism the iOS "End
/// Call" ongoing-call action below already uses) and do their real work
/// immediately in `onDidReceiveNotificationResponse`, rather than just
/// landing on a screen for the mentor to act on manually.
const _acceptActionId = 'accept';
const _declineActionId = 'decline';

/// A single "Join" action on a `SESSION_STARTING` notification — this fires
/// for an already-accepted/confirmed call whose time has arrived (or that
/// just went live), so there's nothing left to accept, just join. Kept
/// deliberately separate from `_acceptActionId`/`_declineActionId`: an
/// instant SESSION_REQUEST is the one case that genuinely accepts-and-joins
/// in a single step; a scheduled request never does that in one tap (it
/// still needs a confirmed slot first, see `_handleAcceptAction` below) — a
/// "Join" affordance belongs on the later "starting now" notification, not
/// folded into the original request's Accept button.
const _joinActionId = 'join';

/// iOS has no foreground-service concept, so unlike Android's
/// `CallForegroundService` (an ongoing, non-dismissible notification with a
/// live chronometer and an "End call" action, shown in the notification
/// shade for the whole call) there was nothing at all showing on iOS while
/// a call was active — no reminder it's running, no way to end it except
/// reopening the app. A plain local notification can't replicate the live
/// chronometer (that needs a Live Activity / ActivityKit widget extension,
/// a much bigger native addition), but a static "on call with X, tap to
/// return" notification with a real "End Call" action button covers the
/// actual reported gap. Stable id so re-showing it (shouldn't happen —
/// shown once per call) updates in place rather than stacking duplicates.
const _callOngoingNotificationId = 424242;
const _callOngoingCategoryId = 'uniscope_call_ongoing';

/// iOS notification categories carrying the Accept/Decline/Join actions —
/// Android gets these via AndroidNotificationDetails.actions per-call, but
/// iOS requires every action set to be pre-registered as a named category
/// up front (see _initLocalNotifications) and then referenced by id per
/// notification via DarwinNotificationDetails.categoryIdentifier. Without
/// this, a SESSION_REQUEST/SESSION_STARTING push on iOS showed with sound
/// but no actions at all — a real, confirmed platform gap (Android had
/// one-tap Accept/Decline/Join, iOS was tap-to-open-app only). Both use
/// `foreground: true` for the same reason the Android actions use
/// `showsUserInterface: true` — see _acceptActionId's doc comment above.
const _actionableRequestCategoryId = 'uniscope_actionable_request';
const _joinableNowCategoryId = 'uniscope_joinable_now';
const _endCallActionId = 'END_CALL';

/// Draws an Android notification for [message] (works from both the main and
/// the background isolate). Title/body come from the `notification` block when
/// present, else from the data-only payload's `title`/`body` keys. The
/// full-screen intent + max importance + public lock-screen visibility are what
/// make a locked/dark phone turn its screen on and show the alert.
Future<void> _showAndroidNotification(
  FlutterLocalNotificationsPlugin plugin,
  RemoteMessage message,
) async {
  final title =
      message.notification?.title ?? message.data['title'] as String?;
  final body = message.notification?.body ?? message.data['body'] as String?;
  if (title == null && body == null) return;

  final type = message.data['type'];
  final isCall = _isCallType(type);
  final channelId = isCall ? _callsChannelId : _alertsChannelId;
  // A pending request is Accept/Decline-actionable. SESSION_STARTING is a
  // different case — the call is already accepted/confirmed and its time has
  // arrived (or it just went live), so there's nothing left to accept, just a
  // single "Join". SESSION_ACCEPTED stays a plain, action-free alert.
  final isActionableRequest = type == 'SESSION_REQUEST';
  final isJoinableNow = type == 'SESSION_STARTING';

  await plugin.show(
    (message.messageId ?? '${title}_$body').hashCode,
    title,
    body,
    NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        isCall ? 'Calls' : 'Uniscope',
        channelDescription: isCall
            ? 'Incoming call requests and call reminders.'
            : 'Session updates, messages and reminders.',
        importance: Importance.max,
        priority: Priority.max,
        icon: '@mipmap/ic_launcher',
        playSound: true,
        enableVibration: true,
        // Turns the screen on / pops over the lock screen where the OS allows
        // full-screen intents (see USE_FULL_SCREEN_INTENT in the manifest).
        fullScreenIntent: true,
        visibility: NotificationVisibility.public,
        // A call rings on the ringtone stream and is tagged as a call so
        // Android ranks it above ordinary notifications.
        audioAttributesUsage: isCall
            ? AudioAttributesUsage.notificationRingtone
            : AudioAttributesUsage.notification,
        category: isCall
            ? AndroidNotificationCategory.call
            : type == 'MESSAGE'
            ? AndroidNotificationCategory.message
            : null,
        actions: isActionableRequest
            ? const [
                AndroidNotificationAction(
                  _acceptActionId,
                  'Accept',
                  showsUserInterface: true,
                ),
                AndroidNotificationAction(
                  _declineActionId,
                  'Decline',
                  showsUserInterface: true,
                ),
              ]
            : isJoinableNow
            ? const [
                AndroidNotificationAction(
                  _joinActionId,
                  'Join',
                  showsUserInterface: true,
                ),
              ]
            : null,
      ),
    ),
    payload: message.data.isEmpty ? null : jsonEncode(message.data),
  );
}

/// Wires up FCM: requests permission, uploads the device token to
/// `POST /users/me/push-token` once a user is authenticated, refreshes it
/// if FCM rotates the token later, and — the part this file gained in
/// 2026-09 — renders a real system notification for pushes that arrive
/// while the app is in the FOREGROUND. Android only shows the tray
/// notification by itself when the app is backgrounded/terminated; in the
/// foreground the message is delivered straight to `onMessage` in Dart, so
/// without this the user would only ever see it in the in-app list.
///
/// Web is skipped — FCM web push needs a VAPID key + service worker setup
/// that hasn't been done for this project, and this app's only real target
/// for push is the native mobile builds.
class PushService {
  PushService(this._ref);

  final Ref _ref;
  final _localNotifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  /// Called from `main.dart` on *every* transition into an authenticated
  /// state — a fresh login, an account switch, or an app relaunch with a
  /// hydrated session. The one-time listener/permission setup happens once
  /// ([_setupOnce]); the **token upload runs every time**, so the server's
  /// single `PushToken` row for this device is always re-bound to whoever
  /// is currently signed in.
  ///
  /// Before this split the whole method was guarded by `_initialized`, so
  /// switching accounts without killing the app left the device's push
  /// token registered to the *previous* user — every notification for that
  /// user then landed on this device (now showing someone else), and
  /// notifications for the current user went nowhere.
  Future<void> initializeAndRegister() async {
    if (kIsWeb) return;
    try {
      await _setupOnce();
      // On iOS, FirebaseMessaging.getToken() needs an APNs token to already
      // be attached — iOS delivers that token to the app asynchronously
      // (via didRegisterForRemoteNotificationsWithDeviceToken) some short
      // time after requestPermission()/registerForRemoteNotifications(),
      // not synchronously. Calling getToken() before that arrives throws,
      // and the outer catch here swallowed it silently — so on iOS this
      // method could run to completion having uploaded nothing, with no
      // visible error, and the device would just never get a push token
      // registered at all. Android has no such handshake and was never
      // affected. Poll briefly for the APNs token first; if it genuinely
      // never arrives (push permission denied, or a real APNs/entitlement
      // misconfiguration), skip getToken() rather than let it throw.
      if (Platform.isIOS) {
        var apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        for (var i = 0; apnsToken == null && i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        }
        if (apnsToken == null) return; // no push this run — nothing to upload
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _upload(token);
    } catch (_) {
      // No Firebase app available on this run — push just won't work.
    }
  }

  /// Permission, local-notification plugin, and the FCM listeners — all of
  /// which must be wired exactly once per process.
  Future<void> _setupOnce() async {
    if (_initialized) return;
    _initialized = true;

    await _initLocalNotifications();

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    // iOS: let the system show the push itself while the app is open.
    //
    // The foreground banner used to come from a local notification we drew in
    // `_showLocalNotification`, with this option left off (it was turned off
    // on 2026-10-06 to stop a double banner). That never reliably showed on
    // iOS: AppDelegate does not hand the notification-centre delegate to
    // Flutter, so firebase_messaging installs itself as the delegate
    // (FLTFirebaseMessagingPlugin.m, `shouldReplaceDelegate`) and answers
    // Apple's "present this?" question for EVERY notification — our local one
    // included — from these persisted options. Off meant "present nothing", so
    // an iPhone showed no banner and no sound while the app was open.
    //
    // So iOS now presents the real push (one banner, no local copy — see the
    // `onMessage` listener below, which skips the local notification on iOS).
    // Android is unchanged: it never shows a foreground push by itself, so it
    // keeps the local notification.
    if (Platform.isIOS) {
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }

    if (Platform.isAndroid) await _askFullScreenPermissionOnce();

    messaging.onTokenRefresh.listen(_upload);

    // Foreground push → draw a heads-up notification (Android won't do it
    // for us here). `fromTap: false` — a *received* push only auto-routes
    // for a live/imminent call (so "mentor accepted" still pulls the
    // aspirant onto the call screen); everything else waits for the user to
    // tap the heads-up.
    FirebaseMessaging.onMessage.listen((message) {
      // A new message (a story reply too) or a session change moves that
      // chat to the top of the Sessions tab, so fetch the list again.
      final type = message.data['type'];
      if (type is String && (type == 'MESSAGE' || type.startsWith('SESSION'))) {
        _ref.invalidate(sessionsListProvider);
      }
      // iOS already presents this push itself (see the presentation options
      // above); drawing a local copy too would show it twice. Android needs
      // the local notification, which also carries the Accept/Decline/Join
      // buttons.
      if (!Platform.isIOS) _showLocalNotification(message);
      _handleDeepLink(message, fromTap: false);
    });

    // A push tapped while the app is backgrounded, or from a cold start
    // (terminated). `fromTap: true` (the default) — route to the related
    // screen, falling back to the in-app Notifications list.
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _handleDeepLink(m));
    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) _handleDeepLink(initialMessage);

    // Android data-only pushes are drawn by us (background isolate), so a tap
    // on one while the app was killed is not an FCM "initial message" — it
    // arrives as the local notification's launch payload instead.
    if (Platform.isAndroid) {
      final launch = await _localNotifications
          .getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true &&
          payload != null &&
          payload.isNotEmpty) {
        try {
          _handleDeepLinkData(
            (jsonDecode(payload) as Map).cast<String, dynamic>(),
          );
        } catch (_) {}
      }
    }
  }

  /// Android 14+ ships "full-screen notifications" switched off for most apps,
  /// and without it a notification can't turn the screen on. Open the system's
  /// switch for this app once (never nag on every launch).
  Future<void> _askFullScreenPermissionOnce() async {
    const key = 'asked_full_screen_intent_v1';
    try {
      const storage = FlutterSecureStorage();
      if (await storage.read(key: key) != null) return;
      await storage.write(key: key, value: '1');
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestFullScreenIntentPermission();
    } catch (_) {
      // Best effort — the notification still shows as a normal heads-up.
    }
  }

  /// Best-effort unbind of this device's push token from the account that's
  /// logging out, so a logged-out phone stops receiving that user's
  /// notifications. The FCM token itself is kept — the next login just
  /// re-uploads it under the new user. [accessToken] is passed explicitly
  /// (captured before the auth state is cleared) so the DELETE still
  /// authenticates.
  Future<void> unregister({required String accessToken}) async {
    if (kIsWeb) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await _ref
          .read(usersApiProvider)
          .deletePushToken(token, accessToken: accessToken);
    } catch (_) {
      // Failed unbind is harmless — the row is reassigned on the next
      // login's re-upload anyway.
    }
  }

  Future<void> _initLocalNotifications() async {
    await _localNotifications.initialize(
      InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          notificationCategories: [
            DarwinNotificationCategory(
              _callOngoingCategoryId,
              actions: [
                DarwinNotificationAction.plain(
                  _endCallActionId,
                  'End Call',
                  options: {
                    DarwinNotificationActionOption.destructive,
                    DarwinNotificationActionOption.foreground,
                  },
                ),
              ],
            ),
            DarwinNotificationCategory(
              _actionableRequestCategoryId,
              actions: [
                DarwinNotificationAction.plain(
                  _acceptActionId,
                  'Accept',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  _declineActionId,
                  'Decline',
                  options: {
                    DarwinNotificationActionOption.destructive,
                    DarwinNotificationActionOption.foreground,
                  },
                ),
              ],
            ),
            DarwinNotificationCategory(
              _joinableNowCategoryId,
              actions: [
                DarwinNotificationAction.plain(
                  _joinActionId,
                  'Join',
                  options: {DarwinNotificationActionOption.foreground},
                ),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        // The ongoing-call notification's "End Call" action (iOS) — routes
        // through the same CallPresence hook the minimized mini-bar's own
        // End button already uses, so it works identically whether the app
        // was foregrounded, backgrounded, or just got foregrounded by this
        // very action tap (the `foreground` option above guarantees that).
        if (response.actionId == _endCallActionId) {
          CallPresence.instance.onEnd?.call();
          return;
        }
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final data = (jsonDecode(payload) as Map).cast<String, dynamic>();
          if (response.actionId == _acceptActionId) {
            _handleAcceptAction(data);
          } else if (response.actionId == _declineActionId) {
            _handleDeclineAction(data);
          } else if (response.actionId == _joinActionId) {
            final sessionId = data['sessionId'] as String?;
            if (sessionId != null) _navigate('/call/$sessionId');
          } else {
            _handleDeepLinkData(data);
          }
        } catch (_) {
          // Malformed payload — nothing to route to.
        }
      },
    );
    final android = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await _checkChannelHealth(android);
  }

  /// Runs on every app start (so it also covers every future version). If the
  /// phone has left our notification channels silent/low-priority, create the
  /// next channel version once — a fresh channel starts with the settings we
  /// ask for. If sound is still blocked after that (or notifications are off
  /// entirely), ask the user once a day to turn it on in system settings; an
  /// app is not allowed to flip that switch itself.
  Future<void> _checkChannelHealth(
    AndroidFlutterLocalNotificationsPlugin? android,
  ) async {
    if (android == null) return;
    const repairKey = 'channel_repair_done_v1';
    const promptKey = 'sound_prompt_day_v1';
    try {
      var all = await _resolveChannels(android);
      var alertsOk = _channelHealthy(all, _alertsChannelId);
      var callsOk = _channelHealthy(all, _callsChannelId);

      const storage = FlutterSecureStorage();
      if ((!alertsOk || !callsOk) &&
          await storage.read(key: repairKey) == null) {
        await storage.write(key: repairKey, value: '1');
        if (!alertsOk) {
          final next =
              int.parse(_alertsChannelId.substring(_alertsBase.length)) + 1;
          await android.createNotificationChannel(_alertsChannel(next));
        }
        if (!callsOk) {
          final next =
              int.parse(_callsChannelId.substring(_callsBase.length)) + 1;
          await android.createNotificationChannel(_callsChannel(next));
        }
        all = await _resolveChannels(android);
        alertsOk = _channelHealthy(all, _alertsChannelId);
        callsOk = _channelHealthy(all, _callsChannelId);
      }

      final enabled = await android.areNotificationsEnabled() ?? true;
      if (enabled && alertsOk && callsOk) return;

      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      if (await storage.read(key: promptKey) == today) return;
      await storage.write(key: promptKey, value: today);
      // Give the first screen a moment to appear before putting a dialog on it.
      await Future<void>.delayed(const Duration(seconds: 6));
      _showSoundSettingsDialog(enabled ? _alertsChannelId : null);
    } catch (_) {
      // Best effort — never block startup on a notification check.
    }
  }

  void _showSoundSettingsDialog(String? channelId) {
    final navigator = rootNavigatorKey.currentState;
    final context = rootNavigatorKey.currentContext;
    if (navigator == null || context == null) return;
    navigator.push(
      DialogRoute<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Turn on notification sound'),
          content: const Text(
            'Uniscope notifications are silent on this phone. Open the '
            'settings and switch on "Allow playing sound" (and floating / '
            'lock-screen notifications) so you hear messages and call '
            'requests.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Not now'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                const MethodChannel('uniscope/permissions').invokeMethod(
                  'openChannelSettings',
                  {'channelId': channelId},
                );
              },
              child: const Text('Open settings'),
            ),
          ],
        ),
      ),
    );
  }

  /// iOS-only "on call with X" notification — see the const doc comment
  /// above for why this exists. Android already has the real thing
  /// (`CallForegroundService`); calling this there would just be a second,
  /// redundant notification, so it's a no-op on every other platform.
  Future<void> showCallOngoingNotification({required String peerName}) async {
    if (!Platform.isIOS) return;
    await _localNotifications.show(
      _callOngoingNotificationId,
      'On call with $peerName',
      'Tap to return to the call',
      const NotificationDetails(
        iOS: DarwinNotificationDetails(
          categoryIdentifier: _callOngoingCategoryId,
          presentAlert: true,
          presentBanner: true,
          presentSound: false,
          presentBadge: false,
          interruptionLevel: InterruptionLevel.active,
        ),
      ),
    );
  }

  Future<void> cancelCallOngoingNotification() async {
    if (!Platform.isIOS) return;
    await _localNotifications.cancel(_callOngoingNotificationId);
  }

  /// Draws a push that arrives while the app is open. Android only: iOS
  /// presents the push itself (see [_setupOnce]).
  void _showLocalNotification(RemoteMessage message) {
    _showAndroidNotification(_localNotifications, message);
  }

  /// The "Accept" action on a `SESSION_REQUEST` notification — brings the
  /// app forward (`showsUserInterface: true` guarantees this) and finishes
  /// the accept right here rather than just landing on the Sessions tab, so
  /// answering a call from the lock screen doesn't need a second tap once
  /// the app is up. Only an **instant** request goes straight into the call
  /// — a scheduled one still needs the mentor to pick a concrete 30-min slot
  /// (`showConfirmCallTimeSheet`), which can't be done from a bare
  /// notification action, so that case falls back to the same "/chats"
  /// landing a plain tap already gives.
  Future<void> _handleAcceptAction(Map<String, dynamic> data) async {
    final sessionId = data['sessionId'] as String?;
    if (sessionId == null) return;
    if (data['instant'] != 'true') {
      _navigate('/chats');
      return;
    }
    try {
      await _ref.read(sessionsApiProvider).accept(sessionId);
      _navigate('/call/$sessionId');
    } catch (_) {
      // Already accepted/rejected elsewhere (a concurrent tap from inside
      // the app), or a network hiccup — land on Sessions so the mentor sees
      // the request's real current state instead of a silently-failed tap.
      _navigate('/chats');
    }
  }

  /// The "Decline" action — rejects the request immediately, then lands on
  /// Sessions so the mentor sees it's gone from their pending list. Errors
  /// (already resolved elsewhere, a network hiccup) are swallowed rather
  /// than surfaced — there's no guaranteed Scaffold/context to show them in
  /// at the moment the app has just been foregrounded by this exact action.
  Future<void> _handleDeclineAction(Map<String, dynamic> data) async {
    final sessionId = data['sessionId'] as String?;
    if (sessionId == null) return;
    try {
      await _ref.read(sessionsApiProvider).reject(sessionId);
    } catch (_) {
      // Ignored — see doc comment above.
    }
    _navigate('/chats');
  }

  Future<void> _handleDeepLink(RemoteMessage message, {bool fromTap = true}) =>
      _handleDeepLinkData(message.data, fromTap: fromTap);

  /// Resolves the real CHAT-type session with the call's counterpart and
  /// opens it — NEVER reuse the AUDIO_CALL session's own id as a chat-thread
  /// id. A call session has no chat thread of its own; the backend's
  /// `ChatController.requireChannel` 403s with "This session is not a chat
  /// session" the instant the thread tries to load its history, which
  /// crashed this exact screen (confirmed via a real device + Sentry-less
  /// TestFlight build, 2026-10-01) whenever a scheduled call's "accepted"
  /// notification was tapped more than ~2 minutes before the confirmed time
  /// (the only path that was passing the call session's id here at all —
  /// see the SESSION_ACCEPTED/SESSION_RESCHEDULED branch above).
  Future<void> _openChatForCallSession(String callSessionId) async {
    try {
      final api = _ref.read(sessionsApiProvider);
      final call = await api.findById(callSessionId);
      final me = _ref.read(authControllerProvider).user;
      final Session chat = me?.role == UserRole.mentor
          ? await api.startChatWithStudent(call.aspirantId)
          : await api.create(call.mentorId, SessionKind.chat);
      _navigate('/chats/room', extra: {'sessionId': chat.id});
    } catch (_) {
      // Resolving/creating the chat failed (network hiccup, the call
      // session itself 404'd, etc.) — land on the Sessions tab rather than
      // dead-ending or crashing again on the bad id.
      _navigate('/chats');
    }
  }

  /// Route a push to the screen it's about. [fromTap] is false when the
  /// push was merely *received* in the foreground — in that case only a
  /// live/imminent call auto-navigates; every other type waits for the
  /// user to tap the heads-up notification (which comes back through here
  /// with [fromTap] true).
  Future<void> _handleDeepLinkData(
    Map<String, dynamic> data, {
    bool fromTap = true,
  }) async {
    final type = data['type'];
    final sessionId = data['sessionId'] as String?;
    // A scheduled AUDIO_CALL accept carries `confirmedFor` but deliberately
    // NOT `sessionType` (see SessionsService.accept's own comment — sending
    // sessionType there would auto-navigate the student straight into the
    // call screen hours early). Checking for `confirmedFor` too is what
    // actually catches that case; sessionType alone only ever matches an
    // instant accept, so a scheduled "Request accepted" tap used to fall
    // through to the generic /notifications catch-all below instead of
    // opening the chat thread as intended. confirmedFor is never present on
    // a CHAT-session accept, so this can't misfire there.
    final isCall =
        data['sessionType'] == 'AUDIO_CALL' || data['confirmedFor'] != null;

    // 1. Live / imminent call — pulls the party onto the call screen even
    //    on a foreground receipt.
    //    - SESSION_STARTING fires only when the call is actually live (a
    //      party joined) or ~2 min out (the sweep), so routing on receipt
    //      is right.
    //    - SESSION_ACCEPTED: an Instant accept → into the call. A scheduled
    //      accept carries `confirmedFor` — routing that into a call would
    //      drag the student in hours early, so only a tap acts on it, and
    //      only to open the chat thread.
    //    - SESSION_RESCHEDULED carries the exact same {sessionId,
    //      confirmedFor} shape as a scheduled SESSION_ACCEPTED (reschedule
    //      only ever applies to a call that already has a confirmedFor, so
    //      it's never null here) — same imminent/not-imminent handling.
    if (sessionId != null && isCall) {
      if (type == 'SESSION_STARTING') {
        _navigate('/call/$sessionId');
        return;
      }
      if (type == 'SESSION_ACCEPTED' || type == 'SESSION_RESCHEDULED') {
        final raw = data['confirmedFor'] as String?;
        final confirmedFor = raw == null ? null : DateTime.tryParse(raw);
        final imminent =
            confirmedFor == null ||
            confirmedFor.difference(DateTime.now()) <
                const Duration(minutes: 2);
        if (imminent) {
          _navigate('/call/$sessionId');
        } else if (fromTap) {
          await _openChatForCallSession(sessionId);
        }
        return;
      }
    }

    // 2. Everything below only navigates on an explicit tap — a foreground
    //    receipt just leaves the heads-up notification on screen.
    if (!fromTap) return;

    // A community notification (comment, reply, Spark milestone) opens the post,
    // with its comments showing for a comment or reply.
    final postId = data['postId'];
    if (data['kind'] == 'community' && postId is String && postId.isNotEmpty) {
      _navigate('/community/post/$postId${data['commentId'] != null ? '?comments=1' : ''}');
      return;
    }

    if (type == 'MESSAGE' && sessionId != null) {
      _navigate('/chats/room', extra: {'sessionId': sessionId});
    } else if (type == 'SESSION_REQUEST') {
      _navigate('/chats');
    } else {
      // SESSION_REJECTED / SESSION_ENDED / VERIFICATION / PAYMENT /
      // LOW_BALANCE / SYSTEM / anything unknown → the in-app Notifications
      // list, so a tapped notification always lands somewhere instead of
      // just foregrounding the app wherever it happened to be.
      _navigate('/notifications');
    }
  }

  void _navigate(String target, {Object? extra}) {
    // The call is a minimize-able overlay, not a route — open it directly
    // rather than going through the router's '/call/:id' redirect fallback
    // (same as every other real launch site).
    if (target.startsWith('/call/')) {
      CallOverlayController.instance.open(target.substring('/call/'.length));
      return;
    }
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;
    final router = GoRouter.of(context);
    // /notifications is a top-level route on the root navigator (over the
    // tab shell) — push it. Tab locations (/chats, /chats/room) are
    // switched to with go() so they don't stack a duplicate.
    if (target == '/notifications' || target.startsWith('/community/')) {
      router.push(target);
    } else {
      router.go(target, extra: extra);
    }
  }

  Future<void> _upload(String token) async {
    try {
      await _ref
          .read(usersApiProvider)
          .storePushToken(token, Platform.isIOS ? 'ios' : 'android');
    } catch (_) {
      // A failed upload just means this device won't get pushes until the
      // next successful registration (token refresh, or next launch);
      // never block the app.
    }
  }
}

final pushServiceProvider = Provider<PushService>((ref) => PushService(ref));

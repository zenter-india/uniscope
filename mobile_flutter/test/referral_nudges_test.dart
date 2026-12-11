import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniscope_mobile/core/network/referrals_api.dart';
import 'package:uniscope_mobile/core/referrals/referral_nudges.dart';
import 'package:uniscope_mobile/core/theme/app_theme.dart';
import 'package:uniscope_mobile/features/home/feed/home_walkthrough.dart';
import 'package:uniscope_mobile/features/referrals/refer_home_card.dart';
import 'package:uniscope_mobile/features/referrals/referral_prompt_host.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

class _FakeAuth extends AuthController {
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: UserRole.mentor, displayName: 'Me'),
  );
}

class _AspirantAuth extends AuthController {
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: UserRole.aspirant, displayName: 'Me'),
  );
}

class _SwitchableAuth extends AuthController {
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: UserRole.mentor, displayName: 'Me'),
  );

  void become(UserRole role) => state = AuthState(
    user: AuthUser(id: 'u2', role: role, displayName: 'Other'),
  );
}

/// Answers like the server: rupees for a mentor, Uniminutes for an aspirant.
class _RoleApi extends ReferralsApi {
  _RoleApi(this.role) : super(Dio());
  final UserRole Function() role;
  @override
  Future<ReferralsSummary> getMine() async => ReferralsSummary.fromJson(
    _summary(unit: role() == UserRole.mentor ? 'RUPEES' : 'UNIMINUTES'),
  );
}

class _FakeApi extends ReferralsApi {
  _FakeApi(this.json) : super(Dio());
  final Map<String, dynamic> json;
  @override
  Future<ReferralsSummary> getMine() async => ReferralsSummary.fromJson(json);
}

Map<String, dynamic> _summary({
  String unit = 'RUPEES',
  String? code = 'M11260000001',
  int invited = 0,
  int rewarded = 0,
  int waiting = 0,
  bool enabled = true,
}) => {
  'enabled': enabled,
  'code': code,
  'link': code == null ? null : 'https://www.uniscope.in/r/$code',
  'rewardMinor': 5000,
  'rewardUnit': unit,
  'invitedCount': invited,
  'rewardedCount': rewarded,
  'waitingCount': waiting,
  'earnedMinor': rewarded * 5000,
  'entries': [],
  'applied': null,
  'canAddCode': false,
};

/// What the phone remembers for user "u1".
void _remember(Map<String, dynamic> nudges) =>
    FlutterSecureStorage.setMockInitialValues({
      homeWalkthroughKey('u1'): '1',
      'referral_nudges_u1': jsonEncode(nudges),
    });

/// Pretends the person has just finished the sign-up profile steps.
class _JustOnboarded extends ReferralJustOnboarded {
  @override
  bool build() => true;
}

Future<void> _pump(
  WidgetTester t,
  Widget body,
  Map<String, dynamic> summary, {
  List<Override> overrides = const [],
  AuthController Function()? auth,
}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(body: SingleChildScrollView(child: body)),
      ),
      GoRoute(
        path: '/profile/referrals',
        builder: (_, __) => const Scaffold(body: Text('REFER PAGE')),
      ),
    ],
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(auth ?? _FakeAuth.new),
        referralsApiProvider.overrideWithValue(_FakeApi(summary)),
        ...overrides,
      ],
      child: MaterialApp.router(routerConfig: router, theme: buildAppTheme()),
    ),
  );
  await t.pumpAndSettle(const Duration(milliseconds: 200));
}

/// The tests draw in a stand-in font with wide letters unless the app's own is
/// loaded; a height check needs the real one.
Future<void> _loadAppFont(WidgetTester t) => t.runAsync(() async {
  final loader = FontLoader('Manrope');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('assets/fonts/Manrope-$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
});

const _host = ReferralPromptHost(delay: Duration(milliseconds: 20));

void main() {
  // By default the person has already seen the Home tour, so the prompt is not
  // waiting for it; the tour tests below change that.
  setUp(() {
    HomeTour.instance.reset();
    FlutterSecureStorage.setMockInitialValues({homeWalkthroughKey('u1'): '1'});
  });

  group('rules', () {
    final s = ReferralsSummary.fromJson(_summary());
    const fresh = ReferralNudgeState(loaded: true);

    test(
      'prompt shows for someone who has a code and has done nothing yet',
      () {
        expect(shouldShowInvitePrompt(fresh, s), isTrue);
      },
    );

    test('prompt waits until the saved history has loaded', () {
      expect(shouldShowInvitePrompt(const ReferralNudgeState(), s), isFalse);
    });

    test('no prompt once they have invited someone, or opened the page', () {
      final invited = ReferralsSummary.fromJson(_summary(invited: 1));
      expect(shouldShowInvitePrompt(fresh, invited), isFalse);
      expect(
        shouldShowInvitePrompt(fresh.copyWith(openedScreen: true), s),
        isFalse,
      );
    });

    test('no prompt without a code, or while paused', () {
      expect(
        shouldShowInvitePrompt(
          fresh,
          ReferralsSummary.fromJson(_summary(code: null)),
        ),
        isFalse,
      );
      expect(
        shouldShowInvitePrompt(
          fresh,
          ReferralsSummary.fromJson(_summary(enabled: false)),
        ),
        isFalse,
      );
    });

    test('shown just once, ever', () {
      final now = DateTime(2026, 11, 24, 12);
      final shownLongAgo = fresh.copyWith(
        promptsShown: 1,
        lastPromptAt: now.subtract(const Duration(days: 60)),
      );
      expect(shouldShowInvitePrompt(shownLongAgo, s, now: now), isFalse);
      expect(shouldShowInvitePrompt(fresh, s, now: now), isTrue);
    });

    test('newly paid referrals are counted against what was already seen', () {
      final two = ReferralsSummary.fromJson(_summary(rewarded: 2));
      expect(newlyPaidReferrals(fresh.copyWith(seenRewarded: 0), two), 2);
      expect(newlyPaidReferrals(fresh.copyWith(seenRewarded: 2), two), 0);
      // First time we look: nothing to compare to, so no celebration.
      expect(newlyPaidReferrals(fresh, two), 0);
    });
  });

  group('Home card', () {
    testWidgets('says what you earn, is marked NEW, and has a clear button', (
      t,
    ) async {
      await _pump(t, const ReferHomeCard(), _summary());
      // The amount is set bigger and in orange, so the headline is rich text
      // on two lines.
      expect(
        find.text(
          'Earn ₹50\nfor every PG mentor you invite',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('NEW'), findsOneWidget);
      expect(find.text('Invite now'), findsOneWidget);
    });

    testWidgets('is a slim banner, so the first post stays in view', (t) async {
      await _loadAppFont(t);
      await _pump(t, const ReferHomeCard(), _summary());
      final size = t.getSize(find.byType(ReferHomeCard));
      expect(size.height, lessThanOrEqualTo(100));
      expect(t.takeException(), isNull);

      // Once started it shows progress and is no taller.
      _remember({'opened': true});
      await _pump(
        t,
        const ReferHomeCard(),
        _summary(invited: 8, rewarded: 2, waiting: 4),
      );
      expect(
        t.getSize(find.byType(ReferHomeCard)).height,
        lessThanOrEqualTo(100),
      );
    });

    testWidgets('an aspirant is offered 5 Uniminutes, not rupees', (t) async {
      await _loadAppFont(t);
      await _pump(
        t,
        const ReferHomeCard(),
        _summary(unit: 'UNIMINUTES'),
        auth: _AspirantAuth.new,
      );
      // The same server numbers (5000 minor) read 5 Uniminutes for an aspirant.
      expect(
        find.text(
          'Earn 5 Uniminutes\nfor every PG mentor you invite',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('You get 5 Uniminutes and they get ₹50'),
        findsOneWidget,
      );
      expect(
        t.getSize(find.byType(ReferHomeCard)).height,
        lessThanOrEqualTo(100),
      );
      expect(t.takeException(), isNull);
    });

    test('signing in as someone else does not keep their numbers', () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SwitchableAuth.new),
          referralsApiProvider.overrideWith(
            (ref) =>
                _RoleApi(() => ref.read(authControllerProvider).user!.role),
          ),
        ],
      );
      addTearDown(container.dispose);
      final keep = container.listen(referralsProvider, (_, __) {});
      addTearDown(keep.close);

      var s = await container.read(referralsProvider.future);
      expect(s.rewardLabel, '₹50');

      (container.read(authControllerProvider.notifier) as _SwitchableAuth)
          .become(UserRole.aspirant);
      s = await container.read(referralsProvider.future);
      expect(s.rewardLabel, '5 Uniminutes');
    });

    testWidgets('is no longer NEW once Refer and earn has been opened', (
      t,
    ) async {
      _remember({'opened': true});
      await _pump(t, const ReferHomeCard(), _summary());
      expect(find.text('NEW'), findsNothing);
    });

    testWidgets('shows how you are doing once you have started', (t) async {
      _remember({'opened': true});
      await _pump(
        t,
        const ReferHomeCard(),
        _summary(invited: 8, rewarded: 2, waiting: 4),
      );
      expect(find.text('₹100 earned · 8 invited · 4 waiting'), findsOneWidget);
      expect(find.text('Invite more'), findsOneWidget);
    });

    testWidgets('tapping it opens Refer and earn', (t) async {
      await _pump(t, const ReferHomeCard(), _summary());
      await t.tap(find.text('Invite now'));
      await t.pumpAndSettle();
      expect(find.text('REFER PAGE'), findsOneWidget);
    });

    testWidgets('is hidden while Refer and earn is paused', (t) async {
      await _pump(t, const ReferHomeCard(), _summary(enabled: false));
      expect(find.textContaining('Earn ₹50'), findsNothing);
    });
  });

  group('prompt and celebration', () {
    testWidgets('waits for the Home tour, then comes after it', (t) async {
      // A new person: the tour has not been shown yet.
      FlutterSecureStorage.setMockInitialValues({});
      await _pump(t, _host, _summary());
      await t.pump(const Duration(seconds: 4));
      expect(find.text('Maybe later'), findsNothing);

      // The tour starts (it marks itself seen) and is on screen.
      await t.runAsync(
        () => const FlutterSecureStorage().write(
          key: homeWalkthroughKey('u1'),
          value: '1',
        ),
      );
      HomeTour.instance.begin();
      await t.pump(const Duration(seconds: 4));
      expect(find.text('Maybe later'), findsNothing);

      // It is finished: a short pause, then the prompt.
      HomeTour.instance.end();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Maybe later'), findsNothing);
      await t.pump(const Duration(seconds: 4));
      await t.pumpAndSettle();
      expect(find.text('Maybe later'), findsOneWidget);
    });

    testWidgets('stops waiting for a tour that never starts', (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      await _pump(
        t,
        const ReferralPromptHost(
          delay: Duration(milliseconds: 20),
          tourWait: Duration(seconds: 5),
        ),
        _summary(),
      );
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Maybe later'), findsNothing);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(find.text('Maybe later'), findsOneWidget);
    });

    testWidgets('invites a new user, once, and "Maybe later" closes it', (
      t,
    ) async {
      await _pump(t, _host, _summary());
      expect(
        find.text('Earn ₹50 for every PG mentor you invite'),
        findsOneWidget,
      );
      expect(find.text('Maybe later'), findsOneWidget);
      await t.tap(find.text('Maybe later'));
      await t.pumpAndSettle();
      expect(find.text('Maybe later'), findsNothing);

      // The history is saved, so it is not shown again straight away.
      final raw = await const FlutterSecureStorage().read(
        key: 'referral_nudges_u1',
      );
      final saved = jsonDecode(raw!) as Map<String, dynamic>;
      expect(saved['prompts'], 1);
      expect(saved['lastPrompt'], isNotNull);
    });

    testWidgets(
      'right after the profile steps, the prompt shows within a few seconds',
      (t) async {
        await _pump(
          t,
          const ReferralPromptHost(),
          _summary(),
          overrides: [
            referralJustOnboardedProvider.overrideWith(_JustOnboarded.new),
          ],
        );
        expect(find.text('Maybe later'), findsNothing);
        await t.pump(const Duration(seconds: 3));
        await t.pumpAndSettle();
        expect(find.text('Maybe later'), findsOneWidget);
      },
    );

    testWidgets('otherwise it still waits the usual ten seconds', (t) async {
      await _pump(t, const ReferralPromptHost(), _summary());
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text('Maybe later'), findsNothing);
      await t.pump(const Duration(seconds: 8));
      await t.pumpAndSettle();
      expect(find.text('Maybe later'), findsOneWidget);
    });

    testWidgets('"Invite now" goes to Refer and earn', (t) async {
      await _pump(t, _host, _summary());
      await t.tap(find.text('Invite now'));
      await t.pumpAndSettle();
      expect(find.text('REFER PAGE'), findsOneWidget);
    });

    testWidgets('does not ask someone who already opened the page', (t) async {
      _remember({'opened': true});
      await _pump(t, _host, _summary());
      expect(find.text('Maybe later'), findsNothing);
    });

    testWidgets('does not ask again within three days', (t) async {
      _remember({
        'opened': false,
        'prompts': 1,
        'lastPrompt': DateTime.now().toIso8601String(),
      });
      await _pump(t, _host, _summary());
      expect(find.text('Maybe later'), findsNothing);
    });

    testWidgets('congratulates when someone they invited was paid', (t) async {
      _remember({'opened': true, 'seenRewarded': 1});
      await _pump(t, _host, _summary(invited: 3, rewarded: 2));
      expect(find.text('You earned ₹50!'), findsOneWidget);
      expect(
        find.textContaining('A mentor you invited just got verified'),
        findsOneWidget,
      );
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();

      // Counted as seen: not repeated.
      final raw = await const FlutterSecureStorage().read(
        key: 'referral_nudges_u1',
      );
      expect((jsonDecode(raw!) as Map)['seenRewarded'], 2);
    });

    testWidgets('does not celebrate payments it has never compared before', (
      t,
    ) async {
      _remember({'opened': true});
      await _pump(t, _host, _summary(invited: 3, rewarded: 2));
      expect(find.textContaining('You earned'), findsNothing);
    });
  });
}

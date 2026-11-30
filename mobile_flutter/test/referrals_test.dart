import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniscope_mobile/core/network/referrals_api.dart';
import 'package:uniscope_mobile/core/referrals/pending_referral.dart';
import 'package:uniscope_mobile/features/referrals/invite_code_screen.dart';
import 'package:uniscope_mobile/features/referrals/my_referrals_screen.dart';
import 'package:uniscope_mobile/features/referrals/profile_referral_code.dart';
import 'package:uniscope_mobile/features/referrals/refer_banner.dart';
import 'package:uniscope_mobile/features/referrals/refer_earn_screen.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

class _FakeAuth extends AuthController {
  _FakeAuth(this._role);
  final UserRole _role;

  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: _role, displayName: 'Me'),
  );
}

/// Mirrors the backend's rules for the codes the tests use.
class _FakeApi extends ReferralsApi {
  _FakeApi(this.summary) : super(Dio());
  ReferralsSummary summary;
  String? applied;

  static const _owners = {
    'M11260000001': 'Test Mentor MDMS',
    'A11260000001': 'Test Aspirant One',
  };

  @override
  Future<ReferralsSummary> getMine() async => summary;

  @override
  Future<String> check(String code) async {
    final c = normalizeReferralCode(code);
    if (c == summary.code)
      throw const ReferralException("You can't use your own code.");
    final name = _owners[c];
    if (name == null)
      throw const ReferralException(
        'No one has that code. Check it and try again.',
      );
    return name;
  }

  @override
  Future<String> apply(String code) async {
    if (!RegExp(r'^[AM]\d{11}$').hasMatch(normalizeReferralCode(code))) {
      throw const ReferralException("That doesn't look like a Uniscope code.");
    }
    final name = await check(code);
    applied = normalizeReferralCode(code);
    summary = ReferralsSummary.fromJson({
      ..._json(code: summary.code, rupees: summary.rewardInRupees),
      'applied': {'code': applied, 'referrerName': name},
      'canAddCode': false,
    });
    return name;
  }
}

Map<String, dynamic> _json({
  String? code,
  bool rupees = true,
}) => {
  'code': code,
  'link': code == null ? null : 'https://www.uniscope.in/r/$code',
  'rewardMinor': 5000,
  'rewardUnit': rupees ? 'RUPEES' : 'UNIMINUTES',
  'invitedCount': 4,
  'rewardedCount': 2,
  'waitingCount': 2,
  'earnedMinor': 10000,
  'entries': [
    {
      'alias': 'Calm Heron',
      'inviteeRole': 'MENTOR',
      'joinedAt': '2026-11-21T10:00:00Z',
      'status': 'REWARDED',
      'idSentAt': '2026-11-21T11:00:00Z',
      'verified': true,
      'rewardedAt': '2026-11-22T10:00:00Z',
      'rewardMinor': 5000,
    },
    {
      'alias': 'Bright Otter',
      'inviteeRole': 'MENTOR',
      'joinedAt': '2026-11-20T10:00:00Z',
      'status': 'AWAITING_VERIFICATION',
    },
    {
      'alias': 'Quiet Falcon',
      'inviteeRole': 'MENTOR',
      'joinedAt': '2026-11-18T10:00:00Z',
      'status': 'AWAITING_VERIFICATION',
      'idSentAt': '2026-11-19T10:00:00Z',
    },
    {
      'alias': 'Steady Raven',
      'inviteeRole': 'MENTOR',
      'joinedAt': '2026-11-12T10:00:00Z',
      'status': 'REWARDED',
    },
  ],
  'applied': null,
  'canAddCode': true,
};

Future<_FakeApi> _pump(
  WidgetTester t,
  Widget screen, {
  required UserRole role,
  Map<String, dynamic>? json,
}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi(ReferralsSummary.fromJson(json ?? _json()));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => screen),
      GoRoute(
        path: '/profile-setup',
        builder: (_, __) => const Text('PROFILE SETUP'),
      ),
      GoRoute(
        path: '/profile/referrals/list',
        builder: (_, __) => const MyReferralsScreen(),
      ),
    ],
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => _FakeAuth(role)),
        referralsApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

void main() {
  // In-memory secure storage (the pending referral code is kept there).
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('mentor sees ₹50 reward, code, link and stats', (t) async {
    await _pump(
      t,
      const ReferEarnScreen(),
      role: UserRole.mentor,
      json: _json(code: 'M11260000001'),
    );
    expect(find.text('Invite a PG mentor, earn ₹50'), findsOneWidget);
    expect(find.text('PG mentors only'), findsOneWidget);
    expect(find.textContaining('₹50 goes into your wallet'), findsOneWidget);
    expect(find.text('M11260000001'), findsOneWidget);
    expect(find.text('Share on WhatsApp'), findsOneWidget);
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text('Copy message'), findsOneWidget);
    // One summary card: earned, invited, waiting.
    expect(find.text('Earned'), findsOneWidget);
    expect(find.text('₹100'), findsOneWidget);
    expect(find.text('Invited'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Calm Heron'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('₹50 paid'), findsOneWidget); // Recent
    await t.scrollUntilVisible(
      find.text('How it works and rules'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('How it works and rules'));
    await t.pumpAndSettle();
    expect(
      find.text('You get ₹50 when Uniscope verifies them.'),
      findsOneWidget,
    );
    expect(find.text('Aspirants can’t join with a code.'), findsNothing);
    expect(
      find.textContaining('Aspirants can’t join with a code'),
      findsOneWidget,
    );
  });

  testWidgets('aspirant sees 5 Uniminutes reward', (t) async {
    await _pump(
      t,
      const ReferEarnScreen(),
      role: UserRole.aspirant,
      json: _json(code: 'A11260000001', rupees: false),
    );
    expect(find.text('10 Uniminutes'), findsOneWidget); // Earned
    expect(find.text('Invite a PG mentor, earn 5 Uniminutes'), findsOneWidget);
    expect(
      find.textContaining('5 Uniminutes when a PG mentor you invite is verified'),
      findsOneWidget,
    );
  });

  testWidgets('no unique ID yet shows a hint instead of a code', (t) async {
    await _pump(
      t,
      const ReferEarnScreen(),
      role: UserRole.aspirant,
      json: _json(rupees: false),
    );
    expect(find.textContaining("isn't ready yet"), findsOneWidget);
    expect(find.text('Share on WhatsApp'), findsNothing);
  });

  testWidgets('Refer and earn has no "Got an invite code?" box', (t) async {
    await _pump(
      t,
      const ReferEarnScreen(),
      role: UserRole.mentor,
      json: _json(code: 'M11260000001'),
    );
    await t.scrollUntilVisible(
      find.text('How it works and rules'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Got an invite code?'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('My referrals lists aliases with statuses', (t) async {
    await _pump(
      t,
      const MyReferralsScreen(),
      role: UserRole.mentor,
      json: _json(code: 'M11260000001'),
    );
    expect(find.text('Calm Heron'), findsOneWidget);
    expect(find.text('₹50 paid'), findsWidgets);
    expect(find.text('Verifying'), findsWidgets);
    // Progress tracker on the mentors.
    expect(find.text('Sent college ID'), findsWidgets);
    // Filter chips with counts (no "On hold" filter any more).
    expect(find.text('All 4'), findsOneWidget);
    expect(find.text('Paid 2'), findsOneWidget);
    expect(find.textContaining('On hold'), findsNothing);
    await t.tap(find.text('Verifying 2'));
    await t.pumpAndSettle();
    expect(find.text('Bright Otter'), findsOneWidget);
    expect(find.text('Calm Heron'), findsNothing);
  });

  testWidgets('sign-up code step: bad code errors, good code shows referrer', (
    t,
  ) async {
    final api = await _pump(
      t,
      const InviteCodeScreen(),
      role: UserRole.aspirant,
    );
    await t.enterText(find.byType(TextField), 'HELLO');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(
      find.textContaining("doesn't look like a Uniscope code"),
      findsOneWidget,
    );

    await t.enterText(find.byType(TextField), 'M11260000001');
    await t.pumpAndSettle();
    expect(find.text('Invited by Test Mentor MDMS'), findsOneWidget);
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(api.applied, 'M11260000001');
    expect(find.text('PROFILE SETUP'), findsOneWidget);
  });

  testWidgets('sign-up code step: a pasted invite message becomes the code', (
    t,
  ) async {
    final api = await _pump(
      t,
      const InviteCodeScreen(),
      role: UserRole.aspirant,
    );
    await t.enterText(
      find.byType(TextField),
      'Join me on Uniscope. Use my code when you sign up: https://uniscope.in/r/m11260000001',
    );
    await t.pumpAndSettle();
    // The box now holds just the code.
    final box = t.widget<TextField>(find.byType(TextField));
    expect(box.controller!.text, 'M11260000001');
    expect(find.text('Invited by Test Mentor MDMS'), findsOneWidget);
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(api.applied, 'M11260000001');
  });

  test('normalizeReferralCode pulls the code out of links and messages', () {
    expect(
      normalizeReferralCode('https://uniscope.in/r/m11260000001'),
      'M11260000001',
    );
    expect(
      normalizeReferralCode('Use my code A11260000001 when you sign up'),
      'A11260000001',
    );
    expect(normalizeReferralCode(' m112 6000 0001 '), 'M11260000001');
    expect(normalizeReferralCode('hello'), 'HELLO');
  });

  testWidgets('Home/Wallet card: shows the reward and opens Refer and earn', (
    t,
  ) async {
    await _pump(
      t,
      const Scaffold(body: ReferBanner()),
      role: UserRole.mentor,
      json: _json(code: 'M11260000001'),
    );
    expect(find.text('Invite PG mentors, earn ₹50'), findsOneWidget);
    expect(find.textContaining('4 joined with your code'), findsOneWidget);
  });

  testWidgets('Home/Wallet card hides while Refer and earn is paused', (
    t,
  ) async {
    await _pump(
      t,
      const Scaffold(body: ReferBanner()),
      role: UserRole.mentor,
      json: {
        ..._json(code: 'M11260000001'),
        'enabled': false,
      },
    );
    expect(find.textContaining('Invite PG mentors'), findsNothing);
  });

  testWidgets('paused: Refer and earn says so and hides sharing', (t) async {
    await _pump(
      t,
      const ReferEarnScreen(),
      role: UserRole.mentor,
      json: {
        ..._json(code: 'M11260000001'),
        'enabled': false,
      },
    );
    expect(find.textContaining('is paused right now'), findsOneWidget);
    expect(find.text('Share on WhatsApp'), findsNothing);
  });

  testWidgets('an old non-mentor entry says there is no reward for it', (
    t,
  ) async {
    final json = _json(code: 'M11260000001');
    final entries = [
      for (final e in json['entries'] as List)
        Map<String, dynamic>.from(e as Map),
    ];
    entries[1] = {
      ...entries[1],
      'inviteeRole': 'ASPIRANT',
      'status': 'ON_HOLD',
    };
    await _pump(
      t,
      const MyReferralsScreen(),
      role: UserRole.mentor,
      json: {...json, 'entries': entries},
    );
    expect(
      find.text('Invites are for mentors only, so there is no reward for this one.'),
      findsOneWidget,
    );
  });

  testWidgets('cancelled and limit-reached referrals explain why', (t) async {
    final json = _json(code: 'M11260000001');
    final entries = [
      for (final e in json['entries'] as List)
        Map<String, dynamic>.from(e as Map),
    ];
    entries[0] = {...entries[0], 'status': 'CANCELLED'};
    entries[1] = {
      ...entries[1],
      'status': 'LIMIT_REACHED',
      'inviteeRole': 'MENTOR',
    };
    await _pump(
      t,
      const MyReferralsScreen(),
      role: UserRole.mentor,
      json: {...json, 'entries': entries},
    );
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Monthly limit'), findsOneWidget);
    expect(find.textContaining("didn't meet the rules"), findsOneWidget);
  });

  testWidgets('a verified mentor who is not PG says there is no reward', (
    t,
  ) async {
    final json = _json(code: 'M11260000001');
    final entries = [
      for (final e in json['entries'] as List)
        Map<String, dynamic>.from(e as Map),
    ];
    entries[0] = {
      ...entries[0],
      'status': 'NOT_ELIGIBLE',
      'inviteeRole': 'MENTOR',
      'verified': true,
    };
    await _pump(
      t,
      const MyReferralsScreen(),
      role: UserRole.mentor,
      json: {...json, 'entries': entries},
    );
    expect(find.text('Not PG'), findsOneWidget);
    expect(
      find.text(
        'This mentor is not a PG mentor, so there is no reward for this one.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Profile: a mentor with no code can add one, once', (t) async {
    final api = await _pump(
      t,
      const Scaffold(
        body: SingleChildScrollView(child: ProfileReferralCode()),
      ),
      role: UserRole.mentor,
      json: _json(code: 'M11260000002'),
    );
    expect(find.text('Referral code'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'M11260000001');
    await t.pumpAndSettle();
    expect(find.text('Invited by Test Mentor MDMS'), findsOneWidget);

    await t.tap(find.widgetWithText(OutlinedButton, 'Add code'));
    await t.pumpAndSettle();
    expect(find.text('Add this code?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Add code'));
    await t.pumpAndSettle();

    expect(api.applied, 'M11260000001');
    // Now it is shown as read-only: no input, who invited them.
    expect(find.byType(TextField), findsNothing);
    expect(
      find.text('Invited by Test Mentor MDMS (M11260000001)'),
      findsOneWidget,
    );
    // Let the "Referral code added" message finish.
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('Profile: nothing to add for someone who cannot add a code', (
    t,
  ) async {
    await _pump(
      t,
      const Scaffold(
        body: SingleChildScrollView(child: ProfileReferralCode()),
      ),
      role: UserRole.aspirant,
      json: {..._json(code: 'A11260000001'), 'canAddCode': false},
    );
    expect(find.text('Referral code'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Profile: a bad code shows the reason and is not added', (
    t,
  ) async {
    final api = await _pump(
      t,
      const Scaffold(
        body: SingleChildScrollView(child: ProfileReferralCode()),
      ),
      role: UserRole.mentor,
      json: _json(code: 'M11260000002'),
    );
    await t.enterText(find.byType(TextField), 'M99999999999');
    await t.pumpAndSettle();
    expect(find.textContaining('No one has that code'), findsOneWidget);
    expect(api.applied, isNull);
  });

  testWidgets('sign-up code step: Skip goes on without applying', (t) async {
    final api = await _pump(t, const InviteCodeScreen(), role: UserRole.mentor);
    await t.tap(find.text("Skip, I don't have a code"));
    await t.pumpAndSettle();
    expect(api.applied, isNull);
    expect(find.text('PROFILE SETUP'), findsOneWidget);
  });

  group('codes from links and Play Store', () {
    test('referral links', () {
      expect(
        referralCodeFromUri(Uri.parse('https://uniscope.in/r/M11260000001')),
        'M11260000001',
      );
      expect(
        referralCodeFromUri(
          Uri.parse('https://www.uniscope.in/r/a11260000001'),
        ),
        'A11260000001',
      );
      expect(
        referralCodeFromUri(
          Uri.parse('https://uniscope.in/r/M11260000001?utm=x'),
        ),
        'M11260000001',
      );
      expect(
        referralCodeFromUri(Uri.parse('https://uniscope.in/r/HELLO')),
        isNull,
      );
      expect(
        referralCodeFromUri(Uri.parse('https://uniscope.in/download')),
        isNull,
      );
      expect(
        referralCodeFromUri(Uri.parse('https://evil.example/r/M11260000001')),
        isNull,
      );
    });

    test('Play install referrer', () {
      expect(
        referralCodeFromInstallReferrer('uniscope_ref=M11260000001'),
        'M11260000001',
      );
      expect(
        referralCodeFromInstallReferrer('uniscope_ref%3DM11260000001'),
        'M11260000001',
      );
      expect(
        referralCodeFromInstallReferrer(
          'utm_source=google-play&utm_medium=organic',
        ),
        isNull,
      );
      expect(referralCodeFromInstallReferrer(null), isNull);
      expect(referralCodeFromInstallReferrer('uniscope_ref=junk'), isNull);
    });
  });
}

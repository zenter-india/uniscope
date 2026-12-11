import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/coach_targets.dart';
import 'package:uniscope_mobile/features/home/feed/home_walkthrough.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

UserRole role = UserRole.aspirant;

class _FakeAuth extends AuthController {
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: role, displayName: 'Me'),
  );
}

/// What the lit pen, a button elsewhere and the Discover tab did.
int penTaps = 0;
int otherTaps = 0;
int tabTaps = 0;

/// A stand-in for Home: the invisible tour host, the real pen key on a
/// button, another button elsewhere, and one bottom tab (Discover). The other
/// buttons the tour points at are missing, so the tour skips past them.
/// [penOpensPage] makes the pen push a page, like the real pen opens a menu.
Future<void> _openHome(
  WidgetTester t, {
  Key? key,
  bool penOpensPage = false,
}) async {
  penTaps = 0;
  otherTaps = 0;
  tabTaps = 0;
  await t.pumpWidget(
    ProviderScope(
      key: key,
      overrides: [authControllerProvider.overrideWith(_FakeAuth.new)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const HomeWalkthroughHost(
                    delay: Duration(milliseconds: 20),
                    targetWait: Duration(milliseconds: 300),
                  ),
                  KeyedSubtree(
                    key: CoachTargets.pen,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        penTaps++;
                        if (penOpensPage) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(),
                                body: const Text('Composer page'),
                              ),
                            ),
                          );
                        }
                      },
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(Icons.edit_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                  TextButton(
                    onPressed: () => otherTaps++,
                    child: const Text('Somewhere else'),
                  ),
                  const Spacer(),
                  KeyedSubtree(
                    key: CoachTargets.tab('Discover'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => tabTaps++,
                      child: const SizedBox(
                        width: 60,
                        height: 50,
                        child: Icon(Icons.explore_outlined),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // The tour has an endless pulse, so pump by time, never settle.
  await t.pump(const Duration(milliseconds: 100));
  await t.pump(const Duration(milliseconds: 100));
}

Future<String?> _seenFlag() =>
    const FlutterSecureStorage().read(key: homeWalkthroughKey('u1'));

Future<void> _wait(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Past the welcome card, onto the pen.
Future<void> _start(WidgetTester t) async {
  await t.tap(find.text('Start tour'));
  await _wait(t, 200);
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    role = UserRole.aspirant;
  });

  testWidgets('first visit says hello and offers the tour', (t) async {
    await _openHome(t);

    expect(find.text('Welcome to Uniscope'), findsOneWidget);
    expect(find.text('Start tour'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    // Already remembered as seen, before the person has done anything.
    expect(await _seenFlag(), '1');
  });

  testWidgets('Start tour lights up the pen and says what to do', (t) async {
    await _openHome(t);
    await _start(t);

    expect(find.text('Write a post'), findsOneWidget);
    expect(find.textContaining('Tap the pen'), findsOneWidget);
    expect(find.text('Step 1 of 9'), findsOneWidget);
    expect(find.text('Skip tour'), findsOneWidget);
  });

  testWidgets('tapping the lit pen really does it, then the tour moves on', (
    t,
  ) async {
    await _openHome(t);
    await _start(t);

    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 200);
    // The tap reached the real button, and the tour stepped aside.
    expect(penTaps, 1);
    expect(find.text('Write a post'), findsNothing);

    // The story, reaction and comment buttons are missing from this stand-in,
    // so those steps are skipped and the Discover tab is explained next.
    await _wait(t, 2500);
    expect(find.text('Explore colleges'), findsOneWidget);
    expect(find.textContaining('read honest reviews'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('a tab step explains only: the tab is not opened by accident', (
    t,
  ) async {
    await _openHome(t);
    await _start(t);
    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 2800);
    expect(find.text('Explore colleges'), findsOneWidget);

    await t.tap(find.byIcon(Icons.explore_outlined), warnIfMissed: false);
    await _wait(t, 200);
    expect(tabTaps, 0);
    expect(find.text('Explore colleges'), findsOneWidget);
  });

  testWidgets('Next moves on, and the tour ends with a thank-you', (t) async {
    await _openHome(t);
    await _start(t);
    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 2800);

    await t.tap(find.text('Next'));
    // Mentors, Sessions, Wallet and Profile are missing here, so it is over.
    await _wait(t, 1800);
    expect(find.text("You're all set. Enjoy Uniscope!"), findsOneWidget);
    expect(find.text('Skip tour'), findsNothing);
  });

  testWidgets('a mentor reads mentor wording', (t) async {
    role = UserRole.mentor;
    await _openHome(t);
    await _start(t);
    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 2800);

    expect(find.textContaining('Review your own college'), findsOneWidget);
    expect(find.textContaining('read honest reviews'), findsNothing);
  });

  testWidgets('tapping anywhere else while it is lit does nothing', (t) async {
    await _openHome(t);
    await _start(t);

    await t.tap(find.text('Somewhere else'), warnIfMissed: false);
    await _wait(t, 200);
    expect(otherTaps, 0);
    expect(penTaps, 0);
    expect(find.text('Write a post'), findsOneWidget);
  });

  testWidgets('waits while the pen has a page open, then carries on', (
    t,
  ) async {
    await _openHome(t, penOpensPage: true);
    await _start(t);

    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 1200);
    expect(find.text('Composer page'), findsOneWidget);
    // Not covering the page the person is on.
    expect(find.text('Skip tour'), findsNothing);
    expect(find.text('Explore colleges'), findsNothing);

    // Back on Home: the tour picks up where it was.
    Navigator.of(t.element(find.text('Composer page'))).pop();
    await _wait(t, 3500);
    expect(find.text('Explore colleges'), findsOneWidget);
  });

  testWidgets('Not now closes it, and it never comes back', (t) async {
    await _openHome(t);
    expect(find.text('Welcome to Uniscope'), findsOneWidget);

    await t.tap(find.text('Not now'));
    await _wait(t, 200);
    expect(find.text('Welcome to Uniscope'), findsNothing);

    // Home opens again later (a fresh start of the screen): nothing shows.
    await _openHome(t, key: UniqueKey());
    expect(find.text('Welcome to Uniscope'), findsNothing);
  });

  testWidgets('Skip tour closes it part-way', (t) async {
    await _openHome(t);
    await _start(t);
    expect(find.text('Write a post'), findsOneWidget);

    await t.tap(find.text('Skip tour'));
    await _wait(t, 200);
    expect(find.text('Write a post'), findsNothing);
    expect(find.text('Skip tour'), findsNothing);
  });
}

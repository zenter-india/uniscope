import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/coach_targets.dart';
import 'package:uniscope_mobile/features/home/feed/home_walkthrough.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

class _FakeAuth extends AuthController {
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: UserRole.aspirant, displayName: 'Me'),
  );
}

/// What the lit pen and a button elsewhere did.
int penTaps = 0;
int otherTaps = 0;

/// A stand-in for Home: the invisible tour host, the real pen key on a
/// button, and another button elsewhere. [penOpensPage] makes the pen push a
/// page, like the real pen opens a menu or the composer.
Future<void> _openHome(
  WidgetTester t, {
  Key? key,
  bool penOpensPage = false,
}) async {
  penTaps = 0;
  otherTaps = 0;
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
                  const SizedBox(height: 120),
                  TextButton(
                    onPressed: () => otherTaps++,
                    child: const Text('Somewhere else'),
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

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('first visit lights up the pen and says what to do', (t) async {
    await _openHome(t);

    expect(find.text('Write a post'), findsOneWidget);
    expect(find.textContaining('Tap the pen'), findsOneWidget);
    expect(find.text('Skip tour'), findsOneWidget);
    // Already remembered as seen, before the person has done anything.
    expect(await _seenFlag(), '1');
  });

  testWidgets('tapping the lit pen really does it, then the tour moves on', (
    t,
  ) async {
    await _openHome(t);

    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 200);
    // The tap reached the real button, and the tour stepped aside.
    expect(penTaps, 1);
    expect(find.text('Write a post'), findsNothing);

    // Every other button of the tour is missing from this stand-in Home, so
    // after a moment the tour is over and says so.
    await _wait(t, 1500);
    expect(find.text("You're all set. Enjoy Uniscope!"), findsOneWidget);
    expect(find.text('Skip tour'), findsNothing);
  });

  testWidgets('tapping anywhere else while it is lit does nothing', (t) async {
    await _openHome(t);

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

    await t.tap(find.byIcon(Icons.edit_outlined));
    await _wait(t, 1200);
    expect(find.text('Composer page'), findsOneWidget);
    // Not covering the page the person is on.
    expect(find.text('Skip tour'), findsNothing);
    expect(find.text("You're all set. Enjoy Uniscope!"), findsNothing);

    // Back on Home: the tour picks up and finishes.
    Navigator.of(t.element(find.text('Composer page'))).pop();
    await _wait(t, 2500);
    expect(find.text("You're all set. Enjoy Uniscope!"), findsOneWidget);
  });

  testWidgets('Skip tour closes it, and it never comes back', (t) async {
    await _openHome(t);
    expect(find.text('Write a post'), findsOneWidget);

    await t.tap(find.text('Skip tour'));
    await _wait(t, 200);
    expect(find.text('Write a post'), findsNothing);
    expect(find.text('Skip tour'), findsNothing);

    // Home opens again later (a fresh start of the screen): nothing shows.
    await _openHome(t, key: UniqueKey());
    expect(find.text('Write a post'), findsNothing);
  });
}

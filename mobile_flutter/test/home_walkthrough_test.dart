import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/home_walkthrough.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

class _FakeAuth extends AuthController {
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: UserRole.aspirant, displayName: 'Me'),
  );
}

/// Opens "Home" (just the invisible host) for user u1.
Future<void> _openHome(WidgetTester t, {Key? key}) async {
  await t.pumpWidget(
    ProviderScope(
      key: key,
      overrides: [authControllerProvider.overrideWith(_FakeAuth.new)],
      child: const MaterialApp(
        home: Scaffold(
          body: HomeWalkthroughHost(delay: Duration(milliseconds: 20)),
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 50));
  await t.pumpAndSettle();
}

Future<String?> _seenFlag() =>
    const FlutterSecureStorage().read(key: homeWalkthroughKey('u1'));

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('first visit: four cards, then Got it closes them', (t) async {
    await _openHome(t);

    expect(find.text('Share what you know'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    // It is already remembered as seen, before the person has done anything.
    expect(await _seenFlag(), '1');

    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(find.text('React to posts'), findsOneWidget);
    // The reactions are shown by name.
    expect(find.text('Got in'), findsOneWidget);
    expect(find.text('Honest take'), findsOneWidget);

    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(find.text('Comment or answer'), findsOneWidget);
    expect(find.text('Mentor answer'), findsOneWidget);

    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(find.text('Stories last 24 hours'), findsOneWidget);
    expect(find.text('Your story'), findsOneWidget);
    // The last card has Got it and no Skip.
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Skip').hitTestable(), findsNothing);

    await t.tap(find.text('Got it'));
    await t.pumpAndSettle();
    expect(find.text('Stories last 24 hours'), findsNothing);
  });

  testWidgets('Skip closes it, and it never comes back', (t) async {
    await _openHome(t);
    expect(find.text('Share what you know'), findsOneWidget);

    await t.tap(find.text('Skip'));
    await t.pumpAndSettle();
    expect(find.text('Share what you know'), findsNothing);

    // Home opens again later (a fresh start of the screen): nothing shows.
    await _openHome(t, key: UniqueKey());
    expect(find.text('Share what you know'), findsNothing);
  });

  testWidgets('someone who has seen it already is not shown it', (t) async {
    FlutterSecureStorage.setMockInitialValues({homeWalkthroughKey('u1'): '1'});
    await _openHome(t);
    expect(find.text('Share what you know'), findsNothing);
  });
}

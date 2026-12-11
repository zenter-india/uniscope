import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniscope_mobile/core/theme/app_theme.dart';
import 'package:uniscope_mobile/features/mentors/mentor_list_screen.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

// A mentor keeps a saved-mentors list like an aspirant does: the red heart sits
// in the Mentors app bar and opens it.
class _Auth extends AuthController {
  _Auth(this.role);
  final UserRole role;

  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: role, displayName: 'Me'),
  );
}

Future<void> _open(WidgetTester t, UserRole role) async {
  t.view.physicalSize = const Size(411, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const MentorListScreen(),
        routes: [
          GoRoute(
            path: 'mentors/saved',
            builder: (_, __) => const Scaffold(body: Text('SAVED PAGE')),
          ),
        ],
      ),
    ],
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => _Auth(role)),
        mentorsListProvider.overrideWith((ref, filters) async => const []),
      ],
      child: MaterialApp.router(routerConfig: router, theme: buildAppTheme()),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final role in [UserRole.mentor, UserRole.aspirant]) {
    testWidgets('${role.name}: the saved-mentors heart is in the app bar', (
      t,
    ) async {
      await _open(t, role);
      expect(find.byTooltip('Saved mentors'), findsOneWidget);
    });
  }

  testWidgets('a mentor taps the heart and the saved page opens', (t) async {
    await _open(t, UserRole.mentor);
    await t.tap(find.byTooltip('Saved mentors'));
    await t.pumpAndSettle();
    expect(find.text('SAVED PAGE'), findsOneWidget);
  });
}

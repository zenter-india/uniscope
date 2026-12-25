import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/users_api.dart';
import 'package:uniscope_mobile/features/profile/edit_profile_screen.dart';
import 'package:uniscope_mobile/state/auth_controller.dart' show UserRole;

UserProfile _profile(
  UserRole role, {
  String? degree,
  String? spec,
  String? college,
}) => UserProfile(
  id: 'u1',
  role: role,
  displayName: 'Asha',
  verificationStatus: 'DRAFT',
  isActive: true,
  createdAt: '2026-01-01T00:00:00.000Z',
  stream: 'Medical',
  qualification: degree,
  specialization: spec,
  universityName: college,
);

Future<void> _pump(WidgetTester t, UserProfile p) async {
  t.view.physicalSize = const Size(400, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [myProfileProvider.overrideWith((ref) async => p)],
      child: const MaterialApp(home: EditProfileScreen()),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a mentor sees their degree, specialization and college', (
    t,
  ) async {
    await _pump(
      t,
      _profile(
        UserRole.mentor,
        degree: 'MD/MS',
        spec: 'Paediatrics',
        college: 'AIIMS Delhi',
      ),
    );
    expect(find.text('Field of study'), findsOneWidget);
    expect(find.text('Degree'), findsOneWidget);
    expect(find.text('MD/MS'), findsOneWidget);
    expect(find.text('Specialization'), findsOneWidget);
    expect(find.text('Paediatrics'), findsOneWidget);
    expect(find.text('College'), findsOneWidget);
    expect(find.text('AIIMS Delhi'), findsOneWidget);
  });

  testWidgets('rows that are not set are left out, not shown as dashes', (
    t,
  ) async {
    await _pump(t, _profile(UserRole.mentor));
    expect(find.text('Degree'), findsNothing);
    expect(find.text('Specialization'), findsNothing);
    expect(find.text('College'), findsNothing);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/sharing/share_impact_nudge.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

class _FakeAuth extends AuthController {
  _FakeAuth(this.role);
  final UserRole role;
  @override
  AuthState build() => AuthState(
    user: AuthUser(id: 'u1', role: role, displayName: 'Me'),
  );
}

ProviderContainer _container(UserRole role) => ProviderContainer(
  overrides: [authControllerProvider.overrideWith(() => _FakeAuth(role))],
);

/// Lets the saved history be read.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('Share your impact NEW tag', () {
    test('is new for a mentor who has not opened it', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final c = _container(UserRole.mentor);
      addTearDown(c.dispose);
      c.listen(shareImpactIsNewProvider, (_, __) {});
      expect(c.read(shareImpactIsNewProvider), isFalse); // history not read yet
      await _settle();
      await _settle();
      expect(c.read(shareImpactIsNewProvider), isTrue);
    });

    test('goes away once opened, and stays away after a restart', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final c = _container(UserRole.mentor);
      addTearDown(c.dispose);
      c.listen(shareImpactIsNewProvider, (_, __) {});
      await _settle();
      await _settle();
      expect(c.read(shareImpactIsNewProvider), isTrue);

      c.read(shareImpactNudgeProvider.notifier).markOpened();
      expect(c.read(shareImpactIsNewProvider), isFalse);
      await _settle();

      // A fresh start of the app reads the saved history.
      final again = _container(UserRole.mentor);
      addTearDown(again.dispose);
      again.listen(shareImpactIsNewProvider, (_, __) {});
      await _settle();
      await _settle();
      expect(again.read(shareImpactIsNewProvider), isFalse);
    });

    test('is never new for an aspirant (they have no such screen)', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final c = _container(UserRole.aspirant);
      addTearDown(c.dispose);
      c.listen(shareImpactIsNewProvider, (_, __) {});
      await _settle();
      await _settle();
      expect(c.read(shareImpactIsNewProvider), isFalse);
    });
  });
}

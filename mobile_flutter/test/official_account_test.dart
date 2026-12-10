import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/users_api.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

void main() {
  group('keeping the saved official flag current', () {
    const saved = AuthUser(id: 'u1', role: UserRole.aspirant, displayName: 'Uniscope');
    UserProfile profile({required bool official}) => UserProfile.fromJson({
      'id': 'u1',
      'role': 'ASPIRANT',
      'displayName': 'Uniscope',
      'isOfficial': official,
    });

    test('does nothing until both the saved user and the profile are known', () {
      expect(syncOfficialFlag(null, profile(official: true)), isNull);
      expect(syncOfficialFlag(saved, null), isNull);
    });

    test('does nothing when they already agree', () {
      expect(syncOfficialFlag(saved, profile(official: false)), isNull);
    });

    test('turns the flag on when an admin switched it after login', () {
      final updated = syncOfficialFlag(saved, profile(official: true));
      expect(updated?.isOfficial, isTrue);
      expect(updated?.id, 'u1');
      expect(updated?.displayName, 'Uniscope');
    });

    test('turns it off again when an admin removes it', () {
      final official = saved.copyWith(isOfficial: true);
      expect(syncOfficialFlag(official, profile(official: false))?.isOfficial, isFalse);
    });
  });

  group('the official Uniscope account flag', () {
    test('is off by default, so ordinary users are unchanged', () {
      final u = AuthUser.fromJson({
        'id': 'u1',
        'role': 'ASPIRANT',
        'displayName': 'Someone',
      });
      expect(u.isOfficial, isFalse);
    });

    test('is read from the server user and survives being saved', () {
      final u = AuthUser.fromJson({
        'id': 'u1',
        'role': 'ASPIRANT',
        'displayName': 'Uniscope',
        'isOfficial': true,
      });
      expect(u.isOfficial, isTrue);
      expect(AuthUser.fromJson(u.toJson()).isOfficial, isTrue);
      expect(u.copyWith(displayName: 'Uniscope').isOfficial, isTrue);
    });

    test('comes through the profile into the signed-in user', () {
      final p = UserProfile.fromJson({
        'id': 'u1',
        'role': 'ASPIRANT',
        'displayName': 'Uniscope',
        'isOfficial': true,
      });
      expect(p.isOfficial, isTrue);
      expect(p.toAuthUser().isOfficial, isTrue);

      final ordinary = UserProfile.fromJson({
        'id': 'u2',
        'role': 'MENTOR',
        'displayName': 'Mentor',
      });
      expect(ordinary.isOfficial, isFalse);
      expect(ordinary.toAuthUser().isOfficial, isFalse);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/users_api.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

void main() {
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

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth_controller.dart';
import 'dio_client.dart';

/// UNI-43 Refer & Earn — client for `GET /referrals/me`,
/// `GET /referrals/check` and `POST /referrals/apply`.

enum ReferralStatus {
  rewarded,
  awaitingVerification,
  onHold,

  /// Qualified, but the monthly reward limit was already reached.
  limitReached,

  /// The invited mentor was verified but is not a PG mentor: no reward.
  notEligible,

  /// Cancelled by Uniscope (a paid reward is taken back).
  cancelled,
}

ReferralStatus _statusFrom(String? s) => switch (s) {
  'REWARDED' => ReferralStatus.rewarded,
  'AWAITING_VERIFICATION' => ReferralStatus.awaitingVerification,
  'LIMIT_REACHED' => ReferralStatus.limitReached,
  'NOT_ELIGIBLE' => ReferralStatus.notEligible,
  'CANCELLED' => ReferralStatus.cancelled,
  _ => ReferralStatus.onHold,
};

class ReferralEntry {
  const ReferralEntry({
    required this.alias,
    required this.inviteeRole,
    required this.joinedOn,
    required this.status,
    this.idSentAt,
    this.verified = false,
    this.rewardedAt,
    this.rewardMinor,
  });

  /// Only the invitee's public alias — never a real name or phone number.
  final String alias;
  final UserRole inviteeRole;
  final DateTime joinedOn;
  final ReferralStatus status;

  /// Progress steps for the tracker (null / false = not reached yet).
  final DateTime? idSentAt;
  final bool verified;
  final DateTime? rewardedAt;
  final int? rewardMinor;

  factory ReferralEntry.fromJson(Map<String, dynamic> j) => ReferralEntry(
    alias: j['alias'] as String? ?? '',
    inviteeRole: j['inviteeRole'] == 'MENTOR'
        ? UserRole.mentor
        : UserRole.aspirant,
    joinedOn:
        DateTime.tryParse(j['joinedAt'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
    status: _statusFrom(j['status'] as String?),
    idSentAt: DateTime.tryParse(j['idSentAt'] as String? ?? '')?.toLocal(),
    verified: j['verified'] == true,
    rewardedAt: DateTime.tryParse(j['rewardedAt'] as String? ?? '')?.toLocal(),
    rewardMinor: (j['rewardMinor'] as num?)?.toInt(),
  );
}

class ReferralsSummary {
  const ReferralsSummary({
    required this.code,
    required this.link,
    required this.rewardMinor,
    required this.rewardInRupees,
    required this.invitedCount,
    required this.rewardedCount,
    required this.waitingCount,
    required this.earnedMinor,
    required this.entries,
    this.appliedCode,
    this.appliedReferrerName,
    this.canAddCode = false,
    this.enabled = true,
  });

  /// False while an admin has paused Refer & Earn (no new codes; people
  /// already invited still count).
  final bool enabled;

  /// The user's own code (= uniqueId); null until their profile has a stream.
  final String? code;
  final String? link;
  final int rewardMinor;

  /// Mentors are paid ₹ into the wallet; aspirants get Uniminutes.
  final bool rewardInRupees;
  final int invitedCount;
  final int rewardedCount;
  final int waitingCount;
  final int earnedMinor;
  final List<ReferralEntry> entries;

  /// The code this user joined with, if any.
  final String? appliedCode;
  final String? appliedReferrerName;

  /// True for a mentor who has not added a code yet: they can add one once,
  /// at sign-up or later from Profile. Never for aspirants.
  final bool canAddCode;

  String get rewardLabel => formatReferralAmount(rewardMinor, rewardInRupees);
  String get earnedLabel => formatReferralAmount(earnedMinor, rewardInRupees);

  /// Who gets what when an invited PG mentor is verified: both people are
  /// paid. "You both get ₹50", or "You get 5 Uniminutes and they get ₹50".
  String get everyoneGetsLabel => rewardInRupees
      ? 'You both get $rewardLabel'
      : 'You get $rewardLabel and they get ${formatReferralAmount(rewardMinor, true)}';

  factory ReferralsSummary.fromJson(Map<String, dynamic> j) {
    final applied = j['applied'] as Map<String, dynamic>?;
    return ReferralsSummary(
      enabled: j['enabled'] != false,
      code: j['code'] as String?,
      link: j['link'] as String?,
      rewardMinor: (j['rewardMinor'] as num?)?.toInt() ?? 0,
      rewardInRupees: j['rewardUnit'] == 'RUPEES',
      invitedCount: (j['invitedCount'] as num?)?.toInt() ?? 0,
      rewardedCount: (j['rewardedCount'] as num?)?.toInt() ?? 0,
      waitingCount: (j['waitingCount'] as num?)?.toInt() ?? 0,
      earnedMinor: (j['earnedMinor'] as num?)?.toInt() ?? 0,
      entries: ((j['entries'] as List?) ?? const [])
          .map((e) => ReferralEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      appliedCode: applied?['code'] as String?,
      appliedReferrerName: applied?['referrerName'] as String?,
      canAddCode: j['canAddCode'] == true,
    );
  }
}

/// ₹ for mentors (paise → rupees), Uniminutes for aspirants (1000 minor each).
String formatReferralAmount(int minor, bool rupees) {
  if (rupees) return '₹${minor ~/ 100}';
  final u = minor ~/ 1000;
  return '$u Uniminute${u == 1 ? '' : 's'}';
}

/// Reward wording before the summary has loaded (same rule as the backend).
String referralRewardLabel(UserRole role) =>
    role == UserRole.mentor ? '₹50' : '5 Uniminutes';

/// A user-facing failure with the backend's own message.
class ReferralException implements Exception {
  const ReferralException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Cleans up what someone typed or pasted. Accepts the bare code, or a
/// whole pasted invite link / WhatsApp message containing one
/// ("…sign up: https://uniscope.in/r/M11260000001"), and returns just the code.
String normalizeReferralCode(String raw) {
  final match = RegExp(r'[AaMm]\d{11}').firstMatch(raw);
  if (match != null) return match.group(0)!.toUpperCase();
  return raw.trim().toUpperCase().replaceAll(RegExp(r'\s'), '');
}

class ReferralsApi {
  ReferralsApi(this._dio);
  final Dio _dio;

  Future<ReferralsSummary> getMine() async {
    final res = await _dio.get<Map<String, dynamic>>('/referrals/me');
    return ReferralsSummary.fromJson(res.data!);
  }

  /// Returns the referrer's display name, or throws [ReferralException].
  Future<String> check(String code) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/referrals/check',
        queryParameters: {'code': normalizeReferralCode(code)},
      );
      return res.data!['referrerName'] as String;
    } on DioException catch (e) {
      throw ReferralException(_message(e));
    }
  }

  /// Records the code; returns the referrer's display name.
  Future<String> apply(String code) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/referrals/apply',
        data: {'code': normalizeReferralCode(code)},
      );
      return res.data!['referrerName'] as String;
    } on DioException catch (e) {
      throw ReferralException(_message(e));
    }
  }

  static String _message(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final m = data['message'];
      if (m is String && m.isNotEmpty) return m;
      if (m is List && m.isNotEmpty) return m.join(' ');
    }
    return "Couldn't reach Uniscope. Check your connection and try again.";
  }
}

final referralsApiProvider = Provider<ReferralsApi>(
  (ref) => ReferralsApi(ref.watch(dioProvider)),
);

/// The signed-in person's Refer & Earn numbers. The reward unit depends on who
/// is signed in (Uniminutes for an aspirant, rupees for a mentor), so this is
/// tied to the account and its role: signing in as someone else, or a role
/// change, fetches again instead of showing the previous person's numbers.
final referralsProvider = FutureProvider.autoDispose<ReferralsSummary>((ref) {
  ref.watch(
    authControllerProvider.select((s) => '${s.user?.id}:${s.user?.role}'),
  );
  return ref.watch(referralsApiProvider).getMine();
});

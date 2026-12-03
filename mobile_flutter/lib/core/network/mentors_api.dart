import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dio_client.dart';

class MentorUniversity {
  const MentorUniversity({
    required this.id,
    required this.name,
    required this.slug,
    this.city,
    this.state,
  });

  final String id;
  final String name;
  final String slug;

  /// District/city + state — added 2026-09-19 so a mentor's own profile can
  /// disambiguate same-named colleges (see the mentor detail screen's
  /// `_affiliation` getter) even when a student reaches that profile
  /// directly rather than by drilling in from the college's own page.
  final String? city;
  final String? state;

  /// `"<city>, <state>"`, dropping the city when it's blank, equal to the
  /// state, or already embedded in [name] — same dedup rule the University
  /// model's own `locationLabel` uses. Falls back to just [state] (never
  /// null on a real row) rather than ever rendering nothing.
  String get locationLabel {
    final s = state?.trim();
    if (s == null || s.isEmpty) return '';
    final c = city?.trim();
    final usable =
        c != null &&
        c.isNotEmpty &&
        c.toLowerCase() != s.toLowerCase() &&
        !name.toLowerCase().contains(c.toLowerCase());
    return usable ? '$c, $s' : s;
  }

  factory MentorUniversity.fromJson(Map<String, dynamic> json) =>
      MentorUniversity(
        id: json['id'] as String,
        name: json['name'] as String,
        slug: json['slug'] as String,
        city: json['city'] as String?,
        state: json['state'] as String?,
      );
}

class Mentor {
  const Mentor({
    required this.id,
    required this.displayName,
    this.uniqueId,
    required this.role,
    required this.specialty,
    this.stream,
    this.qualification,
    this.specialization,
    required this.bio,
    this.gender,
    required this.languages,
    required this.pricePerMinuteMinor,
    required this.university,
    this.isAvailable = false,
    this.isVerified = false,
    this.availableDays = const [],
    this.rating,
    this.reviewCount = 0,
    this.yearOfStudy,
    this.studentsHelped,
    this.minutesMentored,
    this.avatarUrl,
  });

  final String id;
  final String displayName;

  /// Public registration number (e.g. "M3300000047") — shown on the mentor
  /// detail screen, never the internal DB id. Null until the mentor has a
  /// stream set on their profile.
  final String? uniqueId;
  final String role;
  final String? avatarUrl;
  final String? specialty;

  /// Mentor's college field of study (Medical/Engineering/Law/etc) — the
  /// primary discovery/filter attribute now that mentors span every stream,
  /// not just medical. `specialty` stays for older mentors who set it before
  /// the Areas-of-Guidance wizard step was removed.
  final String? stream;

  /// The mentor onboarding wizard's "Degree" step answer (e.g. "MBBS",
  /// "B.Tech") — same picklist as `degreesForStream(stream)`.
  final String? qualification;

  /// Medical-stream-only degree specialization (e.g. "Paediatrics") — null
  /// for MBBS and every non-Medical stream.
  final String? specialization;
  final String? bio;

  /// Set once at onboarding, never user-editable afterward — see the
  /// "Gender is set once at onboarding" rule in CLAUDE.md.
  final String? gender;
  final List<String> languages;
  final int pricePerMinuteMinor;
  final MentorUniversity? university;

  /// Whether the mentor is currently accepting call bookings — their own
  /// stated intent, sticky until they flip it themselves (the earlier 24h
  /// auto-expiry was removed backend-side 2026-10-05, see CLAUDE.md). This
  /// is NOT real-time presence: never label it "online". Doesn't affect
  /// whether they're listed, and chat is always allowed regardless.
  final bool isAvailable;

  /// True only once an admin has approved this mentor's ID verification.
  /// This is what the "Verified" badge must gate on — an unverified mentor
  /// still appears in discovery and is still chat-reachable, just without
  /// the badge (see backend MentorResponse.isVerified doc comment).
  final bool isVerified;

  /// Days the mentor says they're generally free. Advisory only — booking is
  /// never blocked by it.
  final List<String> availableDays;
  final double? rating;
  final int reviewCount;
  final int? yearOfStudy;

  /// Track-record stats. Only present on the single-mentor detail
  /// response — null everywhere the list endpoint supplied the model.
  final int? studentsHelped;
  final int? minutesMentored;

  double get pricePerMinuteRupees => pricePerMinuteMinor / 100;

  factory Mentor.fromJson(Map<String, dynamic> json) => Mentor(
    id: json['id'] as String,
    displayName: json['displayName'] as String,
    uniqueId: json['uniqueId'] as String?,
    role: json['role'] as String,
    specialty: json['specialty'] as String?,
    stream: json['stream'] as String?,
    qualification: json['qualification'] as String?,
    specialization: json['specialization'] as String?,
    bio: json['bio'] as String?,
    gender: json['gender'] as String?,
    languages: (json['languages'] as List<dynamic>? ?? [])
        .map((e) => e as String)
        .toList(),
    pricePerMinuteMinor: (json['pricePerMinuteMinor'] as num).toInt(),
    university: json['university'] != null
        ? MentorUniversity.fromJson(json['university'] as Map<String, dynamic>)
        : null,
    isAvailable: json['isAvailable'] as bool? ?? false,
    isVerified: json['isVerified'] as bool? ?? false,
    availableDays: (json['availableDays'] as List<dynamic>? ?? [])
        .map((e) => e as String)
        .toList(),
    rating: (json['rating'] as num?)?.toDouble(),
    reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
    yearOfStudy: (json['yearOfStudy'] as num?)?.toInt(),
    studentsHelped: (json['studentsHelped'] as num?)?.toInt(),
    minutesMentored: (json['minutesMentored'] as num?)?.toInt(),
    avatarUrl: json['avatarUrl'] as String?,
  );
}

class MentorDashboardRecentSession {
  const MentorDashboardRecentSession({
    required this.id,
    required this.aspirantId,
    required this.aspirantDisplayName,
    required this.type,
    required this.status,
    required this.endedAt,
    required this.billedMinutes,
    required this.earnedMinor,
  });

  final String id;
  final String aspirantId;
  final String aspirantDisplayName;

  /// "CHAT" | "AUDIO_CALL".
  final String type;

  /// Always "COMPLETED" today — this list is scoped to completed sessions
  /// server-side — but a real field rather than a hardcoded label.
  final String status;
  final DateTime? endedAt;
  final int billedMinutes;
  final int earnedMinor;

  bool get isCall => type == 'AUDIO_CALL';
  double get earnedRupees => earnedMinor / 100;

  factory MentorDashboardRecentSession.fromJson(Map<String, dynamic> json) =>
      MentorDashboardRecentSession(
        id: json['id'] as String,
        aspirantId: json['aspirantId'] as String,
        aspirantDisplayName: json['aspirantDisplayName'] as String,
        type: json['type'] as String? ?? 'CHAT',
        status: json['status'] as String? ?? 'COMPLETED',
        endedAt: json['endedAt'] != null
            ? DateTime.parse(json['endedAt'] as String)
            : null,
        billedMinutes: (json['billedMinutes'] as num).toInt(),
        earnedMinor: (json['earnedMinor'] as num).toInt(),
      );
}

class MentorDashboardStats {
  const MentorDashboardStats({
    required this.todaysSessionsCount,
    required this.minutesConsultedToday,
    required this.todaysEarningsMinor,
    required this.weeklyEarningsMinor,
    required this.monthlyEarningsMinor,
    required this.totalSessionsCount,
    required this.totalMinutesConsulted,
    this.totalEarningsMinor = 0,
    this.studentsHelpedCount = 0,
    this.chatsCount = 0,
    required this.rating,
    required this.reviewCount,
    required this.recentSessions,
  });

  final int todaysSessionsCount;
  final int minutesConsultedToday;
  final int todaysEarningsMinor;
  final int weeklyEarningsMinor;
  final int monthlyEarningsMinor;
  final int totalSessionsCount;
  final int totalMinutesConsulted;

  /// Lifetime earnings, distinct students helped and chat conversations —
  /// the "Share your impact" card numbers. 0 from an older backend.
  final int totalEarningsMinor;
  final int studentsHelpedCount;
  final int chatsCount;
  final double? rating;
  final int reviewCount;
  final List<MentorDashboardRecentSession> recentSessions;

  double get todaysEarningsRupees => todaysEarningsMinor / 100;
  double get weeklyEarningsRupees => weeklyEarningsMinor / 100;
  double get monthlyEarningsRupees => monthlyEarningsMinor / 100;

  factory MentorDashboardStats.fromJson(
    Map<String, dynamic> json,
  ) => MentorDashboardStats(
    todaysSessionsCount: (json['todaysSessionsCount'] as num).toInt(),
    minutesConsultedToday: (json['minutesConsultedToday'] as num).toInt(),
    todaysEarningsMinor: (json['todaysEarningsMinor'] as num?)?.toInt() ?? 0,
    weeklyEarningsMinor: (json['weeklyEarningsMinor'] as num).toInt(),
    monthlyEarningsMinor: (json['monthlyEarningsMinor'] as num).toInt(),
    totalSessionsCount: (json['totalSessionsCount'] as num).toInt(),
    totalMinutesConsulted: (json['totalMinutesConsulted'] as num).toInt(),
    totalEarningsMinor: (json['totalEarningsMinor'] as num?)?.toInt() ?? 0,
    studentsHelpedCount: (json['studentsHelpedCount'] as num?)?.toInt() ?? 0,
    chatsCount: (json['chatsCount'] as num?)?.toInt() ?? 0,
    rating: (json['rating'] as num?)?.toDouble(),
    reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
    recentSessions: (json['recentSessions'] as List<dynamic>? ?? [])
        .map(
          (e) =>
              MentorDashboardRecentSession.fromJson(e as Map<String, dynamic>),
        )
        .toList(),
  );
}

class MentorsApi {
  MentorsApi(this._dio);

  final Dio _dio;

  /// Server-side discovery filters — mirrors backend `ListMentorsDto`
  /// exactly (`stream`/`qualification`/`specialization`/`language`), so
  /// combining them narrows the query itself instead of downloading every
  /// mentor and filtering in Flutter.
  Future<List<Mentor>> list({
    String? universityId,
    String? stream,
    String? qualification,
    String? specialization,
    String? language,
  }) async {
    // `GET /mentors` is cursor-paginated (backend DEFAULT_LIMIT 20 /
    // MAX_LIMIT 50) ordered newest-first. Walk every page — stopping at
    // page one hid every mentor who signed up before the newest ~20, so
    // most of the roster was invisible in discovery. The mentor count is
    // bounded; the 20-page cap is just a runaway guard (1000 rows).
    final all = <Mentor>[];
    String? cursor;
    for (var page = 0; page < 20; page++) {
      final res = await _dio.get<Map<String, dynamic>>(
        '/mentors',
        queryParameters: {
          'limit': 50,
          'cursor': ?cursor,
          'universityId': ?universityId,
          'stream': ?stream,
          'qualification': ?qualification,
          'specialization': ?specialization,
          'language': ?language,
        },
      );
      final body = res.data!;
      final data = body['data'] as List<dynamic>;
      all.addAll(data.map((e) => Mentor.fromJson(e as Map<String, dynamic>)));
      cursor = body['nextCursor'] as String?;
      if (cursor == null || data.isEmpty) break;
    }
    return all;
  }

  Future<Mentor> getById(String id) async {
    final res = await _dio.get<Map<String, dynamic>>('/mentors/$id');
    return Mentor.fromJson(res.data!);
  }

  Future<MentorDashboardStats> getDashboardStats() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/mentors/me/dashboard-stats',
    );
    return MentorDashboardStats.fromJson(res.data!);
  }
}

final mentorsApiProvider = Provider<MentorsApi>(
  (ref) => MentorsApi(ref.watch(dioProvider)),
);

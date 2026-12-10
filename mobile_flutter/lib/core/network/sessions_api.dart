import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dio_client.dart';

/// Mirrors the backend `SessionType` enum.
enum SessionKind {
  chat('CHAT'),
  audioCall('AUDIO_CALL');

  const SessionKind(this.wire);
  final String wire;
}

/// Fixed pre-paid call slots — mirrors backend CALL_SLOT_MINUTES. Shortest
/// slot is 6 min (was 5, per explicit client request).
const List<int> kCallSlotMinutes = [6, 10, 20];

/// Mirrors the backend `SessionStatus` enum.
enum SessionStatus {
  pending('PENDING'),
  accepted('ACCEPTED'),
  rejected('REJECTED'),
  ringing('RINGING'),
  inProgress('IN_PROGRESS'),
  completed('COMPLETED'),
  cancelled('CANCELLED'),
  expired('EXPIRED'),
  failed('FAILED');

  const SessionStatus(this.wire);
  final String wire;

  static SessionStatus fromWire(String value) => SessionStatus.values
      .firstWhere((s) => s.wire == value, orElse: () => SessionStatus.pending);
}

class Session {
  const Session({
    required this.id,
    required this.aspirantId,
    required this.mentorId,
    required this.aspirantName,
    required this.mentorName,
    this.aspirantUniqueId,
    this.mentorUniqueId,
    this.aspirantAvatarUrl,
    this.mentorAvatarUrl,
    required this.type,
    required this.status,
    required this.ratePerMinuteMinor,
    required this.requestedAt,
    this.startedAt,
    this.endedAt,
    this.billedMinutes = 0,
    this.totalCostMinor = 0,
    this.endReason,
    this.callSlotMinutes,
    this.requestedFor,
    this.requestedForAlt,
    this.confirmedFor,
    this.aspirantJoinedAt,
    this.mentorJoinedAt,
    this.mentorIsAvailable = false,
    this.mentorIsOfficial = false,
    this.mentorAvailableDays = const [],
    this.mentorCollege,
    this.mentorSpecialty,
    this.mentorRating,
    this.mentorReviewCount = 0,
    this.aspirantStream,
    this.aspirantQualification,
    this.aspirantCourse,
    this.lastMessageText,
    this.lastMessageAt,
    this.lastMessageSenderId,
    this.unreadCount = 0,
  });

  final String id;
  final String aspirantId;
  final String mentorId;
  final String aspirantName;
  final String mentorName;

  /// Public registration number (e.g. "A1134500001" / "M3300000047") — shown
  /// under the counterparty's name in the session/chat header instead of a
  /// tap-to-profile link. Null until that party's profile.stream is known.
  final String? aspirantUniqueId;
  final String? mentorUniqueId;
  final String? aspirantAvatarUrl;
  final String? mentorAvatarUrl;
  final String type;
  final SessionStatus status;
  final int ratePerMinuteMinor;
  final String requestedAt;
  final String? startedAt;
  final String? endedAt;
  final int billedMinutes;
  final int totalCostMinor;
  final String? endReason;
  final int? callSlotMinutes;

  /// AUDIO_CALL only: the time the aspirant asked to connect, from the
  /// "When?" step. Null = Instant (connect once the mentor accepts).
  /// Advisory — nothing is reserved; the mentor sees it on the request.
  final DateTime? requestedFor;

  /// AUDIO_CALL only: an optional second preferred time — the aspirant may
  /// offer the mentor two options to pick between.
  final DateTime? requestedForAlt;

  /// AUDIO_CALL only: the concrete 30-minute slot the MENTOR confirmed on
  /// accept, chosen from a strip of half-hour slots around requestedFor /
  /// requestedForAlt. Null = accepted without a slot, or an Instant request.
  /// Unlike requestedFor this is a real commitment (the no-show grace clock
  /// runs from it server-side).
  final DateTime? confirmedFor;
  final String? aspirantJoinedAt;
  final String? mentorJoinedAt;

  /// Expiry-aware "can this mentor be booked for a call right now" — the
  /// backend runs the same isCallAvailable() gate every other surface uses
  /// (SessionResponse.mentorIsAvailable). Defaults false if absent.
  final bool mentorIsAvailable;

  /// True when the "mentor" seat of this session is the official Uniscope
  /// account: a chat-only conversation it started — no call, no mentor
  /// profile page, no student starter prompts. Defaults false if absent.
  final bool mentorIsOfficial;

  /// The mentor's stated free-time windows (kTimeSlots strings, e.g.
  /// "Morning (6 AM - 12 PM)") — lets the call-request sheet's "When?" step
  /// offer them as quick-picks straight from a session row.
  final List<String> mentorAvailableDays;

  // ── In-call context card (populated on GET /sessions/:id) ──────────────
  /// The mentor's college — shown to the aspirant during a call.
  final String? mentorCollege;

  /// The mentor's specialty/specialization (falls back to their stream) —
  /// shown to the aspirant during a call.
  final String? mentorSpecialty;

  /// The mentor's average rating (1–5) and review count. Null with no
  /// reviews yet.
  final double? mentorRating;
  final int mentorReviewCount;

  /// The aspirant's school stream / qualification / target course — shown
  /// to the mentor during a call.
  final String? aspirantStream;
  final String? aspirantQualification;
  final String? aspirantCourse;

  // ── Sessions-list chat preview (CHAT sessions only, GET /sessions) ─────
  /// Text of the most recent message on this chat, or null (an AUDIO_CALL,
  /// or a chat nobody has messaged in yet). Only the list response carries
  /// it — GET /sessions/:id leaves it null.
  final String? lastMessageText;
  final DateTime? lastMessageAt;

  /// User id of whoever sent [lastMessageText] — so the row can show a
  /// "You: " prefix without another lookup.
  final String? lastMessageSenderId;

  /// Messages the OTHER party sent on this CHAT session's channel since the
  /// viewer last opened it — 0 for an AUDIO_CALL, or a chat the viewer just
  /// read. Only the list response (GET /sessions) carries a real value.
  final int unreadCount;

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    id: json['id'] as String,
    aspirantId: json['aspirantId'] as String,
    mentorId: json['mentorId'] as String,
    aspirantName: json['aspirantName'] as String? ?? 'Aspirant',
    mentorName: json['mentorName'] as String? ?? 'Mentor',
    aspirantUniqueId: json['aspirantUniqueId'] as String?,
    mentorUniqueId: json['mentorUniqueId'] as String?,
    aspirantAvatarUrl: json['aspirantAvatarUrl'] as String?,
    mentorAvatarUrl: json['mentorAvatarUrl'] as String?,
    type: json['type'] as String,
    status: SessionStatus.fromWire(json['status'] as String),
    ratePerMinuteMinor: (json['ratePerMinuteMinor'] as num).toInt(),
    requestedAt: json['requestedAt'] as String,
    startedAt: json['startedAt'] as String?,
    endedAt: json['endedAt'] as String?,
    billedMinutes: (json['billedMinutes'] as num?)?.toInt() ?? 0,
    totalCostMinor: (json['totalCostMinor'] as num?)?.toInt() ?? 0,
    endReason: json['endReason'] as String?,
    callSlotMinutes: (json['callSlotMinutes'] as num?)?.toInt(),
    requestedFor: json['requestedFor'] != null
        ? DateTime.tryParse(json['requestedFor'] as String)
        : null,
    requestedForAlt: json['requestedForAlt'] != null
        ? DateTime.tryParse(json['requestedForAlt'] as String)
        : null,
    confirmedFor: json['confirmedFor'] != null
        ? DateTime.tryParse(json['confirmedFor'] as String)
        : null,
    aspirantJoinedAt: json['aspirantJoinedAt'] as String?,
    mentorJoinedAt: json['mentorJoinedAt'] as String?,
    mentorIsAvailable: json['mentorIsAvailable'] as bool? ?? false,
    mentorIsOfficial: json['mentorIsOfficial'] as bool? ?? false,
    mentorAvailableDays:
        (json['mentorAvailableDays'] as List<dynamic>?)
            ?.map((e) => e as String)
            .toList() ??
        const [],
    mentorCollege: json['mentorCollege'] as String?,
    mentorSpecialty: json['mentorSpecialty'] as String?,
    mentorRating: (json['mentorRating'] as num?)?.toDouble(),
    mentorReviewCount: (json['mentorReviewCount'] as num?)?.toInt() ?? 0,
    aspirantStream: json['aspirantStream'] as String?,
    aspirantQualification: json['aspirantQualification'] as String?,
    aspirantCourse: json['aspirantCourse'] as String?,
    lastMessageText: json['lastMessageText'] as String?,
    lastMessageAt: json['lastMessageAt'] != null
        ? DateTime.tryParse(json['lastMessageAt'] as String)
        : null,
    lastMessageSenderId: json['lastMessageSenderId'] as String?,
    unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
  );
}

class CallCredentials {
  const CallCredentials({
    required this.appId,
    required this.channelName,
    required this.token,
    required this.uid,
  });

  final String appId;
  final String channelName;
  final String token;
  final String uid;

  factory CallCredentials.fromJson(Map<String, dynamic> json) =>
      CallCredentials(
        appId: json['appId'] as String,
        channelName: json['channelName'] as String,
        token: json['token'] as String,
        uid: json['uid'] as String,
      );
}

/// Extracts the backend's own `message` (string or validation-error list)
/// from a failed response, so a caller's error UI can show e.g. "confirmedFor
/// must be a 30-minute slot" instead of Dio's generic "response has a status
/// code of 400…" text. Null when the response carries nothing usable.
String? _dioMessage(DioException e) {
  final data = e.response?.data;
  if (data is! Map) return null;
  final m = data['message'];
  if (m is String && m.isNotEmpty) return m;
  if (m is List && m.isNotEmpty) return m.join('\n');
  return null;
}

/// One person in the official account's "New message" search results.
class OfficialUser {
  const OfficialUser({
    required this.id,
    required this.displayName,
    this.uniqueId,
    required this.role,
    this.avatarUrl,
  });

  final String id;
  final String displayName;
  final String? uniqueId;

  /// Raw backend role: `ASPIRANT` or `MENTOR`.
  final String role;
  final String? avatarUrl;

  bool get isMentor => role == 'MENTOR';

  factory OfficialUser.fromJson(Map<String, dynamic> json) => OfficialUser(
    id: json['id'] as String,
    displayName: json['displayName'] as String? ?? 'User',
    uniqueId: json['uniqueId'] as String?,
    role: json['role'] as String? ?? 'ASPIRANT',
    avatarUrl: json['avatarUrl'] as String?,
  );
}

class SessionsApi {
  SessionsApi(this._dio);

  final Dio _dio;

  Future<Session> create(
    String mentorId,
    SessionKind type, {
    int? slotMinutes,
    DateTime? requestedFor,
    DateTime? requestedForAlt,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/sessions',
        data: {
          'mentorId': mentorId,
          'type': type.wire,
          if (slotMinutes != null) 'slotMinutes': slotMinutes,
          if (requestedFor != null)
            'requestedFor': requestedFor.toUtc().toIso8601String(),
          if (requestedForAlt != null)
            'requestedForAlt': requestedForAlt.toUtc().toIso8601String(),
        },
      );
      return Session.fromJson(res.data!);
    } on DioException catch (e) {
      // Surface the backend's own message (e.g. "mentor is offline for
      // calls") instead of a raw DioException string — but preserve the
      // status code so callers can still branch on 409 (see
      // startChatWithMentor's active-session recovery).
      final message = e.response?.data is Map
          ? (e.response?.data as Map)['message']
          : null;
      if (message is String) {
        throw DioException(
          requestOptions: e.requestOptions,
          response: e.response,
          type: e.type,
          message: message,
        );
      }
      rethrow;
    }
  }

  /// Mentor-initiated chat with a student. Backend find-or-creates the CHAT
  /// thread and returns it — allowed for a MENTOR caller with a student they
  /// already share a session with, and for the official Uniscope account with
  /// any user (see SessionsService.startChatWithStudent). Aspirants use
  /// [startChatWithMentor] instead.
  Future<Session> startChatWithStudent(String aspirantId) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/sessions/chat-with/$aspirantId',
      );
      return Session.fromJson(res.data!);
    } on DioException catch (e) {
      final message = e.response?.data is Map
          ? (e.response?.data as Map)['message']
          : null;
      if (message is String) {
        throw DioException(
          requestOptions: e.requestOptions,
          response: e.response,
          type: e.type,
          message: message,
        );
      }
      rethrow;
    }
  }

  /// People search behind the official Uniscope account's "New message"
  /// screen (`GET /sessions/official/users`). Backend refuses everyone else
  /// (403) and returns nothing for a query under 2 characters.
  Future<List<OfficialUser>> searchUsersAsOfficial(String query) async {
    final res = await _dio.get<List<dynamic>>(
      '/sessions/official/users',
      queryParameters: {'q': query},
    );
    return (res.data ?? const [])
        .map((e) => OfficialUser.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Session>> list() async {
    // `GET /sessions` is cursor-paginated (backend DEFAULT_LIMIT 20 /
    // MAX_LIMIT 50). Walk every page — the Sessions tab groups + de-dupes
    // the whole set, so stopping at page one silently dropped entire
    // mentor/student relationships. A user's session count is bounded; the
    // 20-page cap is just a runaway guard (1000 rows).
    final all = <Session>[];
    String? cursor;
    for (var page = 0; page < 20; page++) {
      final res = await _dio.get<Map<String, dynamic>>(
        '/sessions',
        queryParameters: {'limit': 50, 'cursor': ?cursor},
      );
      final body = res.data!;
      final data = body['data'] as List<dynamic>;
      all.addAll(data.map((e) => Session.fromJson(e as Map<String, dynamic>)));
      cursor = body['nextCursor'] as String?;
      if (cursor == null || data.isEmpty) break;
    }
    return all;
  }

  Future<Session> findById(String sessionId) async {
    final res = await _dio.get<Map<String, dynamic>>('/sessions/$sessionId');
    return Session.fromJson(res.data!);
  }

  /// [confirmedFor] — AUDIO_CALL only — is the 30-minute slot the mentor
  /// picked in the confirm sheet. Omit it for an Instant request or to
  /// accept without committing a slot. Sent as a UTC ISO-8601 string.
  Future<Session> accept(String sessionId, {DateTime? confirmedFor}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/sessions/$sessionId/accept',
        data: confirmedFor == null
            ? null
            : {'confirmedFor': confirmedFor.toUtc().toIso8601String()},
      );
      return Session.fromJson(res.data!);
    } on DioException catch (e) {
      throw Exception(_dioMessage(e) ?? e.message ?? '$e');
    }
  }

  Future<Session> reject(String sessionId) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/sessions/$sessionId/reject',
    );
    return Session.fromJson(res.data!);
  }

  Future<Session> cancel(String sessionId) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/sessions/$sessionId/cancel',
    );
    return Session.fromJson(res.data!);
  }

  /// Either party may move an already-confirmed call to a new 30-minute
  /// slot (2026-09-13). Only valid for an ACCEPTED AUDIO_CALL that has a
  /// real `confirmedFor` — an Instant call has no confirmed time to move,
  /// and this isn't a propose-and-reconfirm round trip: whichever side
  /// calls this just moves the time directly and the other party gets a
  /// "call rescheduled" notification, same "one action, other party
  /// informed" shape as `cancel` above. Sent as a UTC ISO-8601 string.
  Future<Session> reschedule(String sessionId, DateTime confirmedFor) async {
    try {
      final res = await _dio.patch<Map<String, dynamic>>(
        '/sessions/$sessionId/reschedule',
        data: {'confirmedFor': confirmedFor.toUtc().toIso8601String()},
      );
      return Session.fromJson(res.data!);
    } on DioException catch (e) {
      throw Exception(_dioMessage(e) ?? e.message ?? '$e');
    }
  }

  Future<CallCredentials> getCallToken(String sessionId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/sessions/$sessionId/call/token',
    );
    return CallCredentials.fromJson(res.data!);
  }

  Future<Session> confirmJoined(String sessionId) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/sessions/$sessionId/call/joined',
    );
    return Session.fromJson(res.data!);
  }

  Future<Session> extendCall(String sessionId) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/sessions/$sessionId/call/extend',
    );
    return Session.fromJson(res.data!);
  }

  Future<Session> endCall(String sessionId, {String? endReason}) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/sessions/$sessionId/call/end',
      data: {if (endReason != null) 'endReason': endReason},
    );
    return Session.fromJson(res.data!);
  }
}

final sessionsApiProvider = Provider<SessionsApi>(
  (ref) => SessionsApi(ref.watch(dioProvider)),
);

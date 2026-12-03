import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/home/feed/blocked_words.dart';
import '../../features/home/feed/scope_post.dart';
import 'dio_client.dart';
import 'reports_api.dart' show ReportReason, ReportReasonValue;

/// A failed community call, with the backend's own message. When a post or
/// comment was rejected for abusive words, [blockedWords] lists them so the
/// app can show exactly what to remove.
class CommunityException implements Exception {
  const CommunityException(
    this.message, {
    this.blockedWords = const [],
    this.reason,
    this.status,
  });

  final String message;

  /// The exact strings to remove (abusive words or contact details).
  final List<String> blockedWords;

  /// Why it was rejected: 'ABUSE' or 'CONTACT'. Null for other errors.
  final String? reason;
  final int? status;

  /// True when the rejected strings are contact details, not abusive words.
  bool get isContact => reason == 'CONTACT';

  @override
  String toString() => message;
}

CommunityException _toCommunityError(Object e) {
  if (e is DioException) {
    final data = e.response?.data;
    var message = 'Something went wrong. Please try again.';
    var words = const <String>[];
    String? reason;
    if (data is Map) {
      final r = data['reason'];
      if (r is String) reason = r;
      final m = data['message'];
      if (m is String) message = m;
      if (m is List && m.isNotEmpty) message = m.join('\n');
      final w = data['blockedWords'];
      if (w is List) words = w.whereType<String>().toList();
    } else if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout) {
      message = 'No connection. Check your internet and try again.';
    }
    return CommunityException(
      message,
      blockedWords: words,
      reason: reason,
      status: e.response?.statusCode,
    );
  }
  return CommunityException(e.toString());
}

class CommunityApi {
  CommunityApi(this._dio);
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (e) {
      throw _toCommunityError(e);
    }
  }

  /// One page of the feed, newest first. [mine] and [saved] narrow it to the
  /// viewer's own or saved posts.
  Future<({List<ScopePost> posts, String? next})> list({
    PostType? type,
    bool saved = false,
    bool mine = false,
    String? cursor,
  }) =>
      _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/community/posts', queryParameters: {
          if (type != null) 'type': type.wire,
          if (saved) 'saved': 'true',
          if (mine) 'mine': 'true',
          'cursor': ?cursor,
        });
        final data = res.data!;
        return (
          posts: (data['data'] as List)
              .map((j) => ScopePost.fromJson(j as Map<String, dynamic>))
              .toList(),
          next: data['nextCursor'] as String?,
        );
      });

  Map<String, dynamic> _postBody({
    required PostType type,
    required String text,
    required int theme,
    required TextAlign align,
    required PostSize size,
    required bool bold,
    List<String>? options,
    int? pollDays,
  }) =>
      {
        'type': type.wire,
        'text': text,
        'theme': theme,
        'align': align == TextAlign.center ? 'center' : 'left',
        'size': size.label,
        'bold': bold,
        'options': ?options,
        'pollDays': ?pollDays,
      };

  /// [options] and [pollDays] are for poll posts only.
  Future<ScopePost> create({
    required PostType type,
    required String text,
    required int theme,
    required TextAlign align,
    required PostSize size,
    required bool bold,
    List<String>? options,
    int? pollDays,
  }) =>
      _guard(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/community/posts',
          data: _postBody(
            type: type,
            text: text,
            theme: theme,
            align: align,
            size: size,
            bold: bold,
            options: options,
            pollDays: pollDays,
          ),
        );
        return ScopePost.fromJson(res.data!);
      });

  /// [options] can only be sent while nobody has voted yet.
  Future<ScopePost> update(
    String id, {
    required PostType type,
    required String text,
    required int theme,
    required TextAlign align,
    required PostSize size,
    required bool bold,
    List<String>? options,
  }) =>
      _guard(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/community/posts/$id',
          data: _postBody(
            type: type,
            text: text,
            theme: theme,
            align: align,
            size: size,
            bold: bold,
            options: options,
          ),
        );
        return ScopePost.fromJson(res.data!);
      });

  /// Votes in a poll, or changes the vote while it is open.
  Future<ScopePoll> vote(String postId, String optionId) => _guard(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          '/community/posts/$postId/vote',
          data: {'optionId': optionId},
        );
        return ScopePoll.fromJson(res.data!['poll'] as Map<String, dynamic>);
      });

  Future<void> delete(String id) => _guard(() => _dio.delete<void>('/community/posts/$id'));

  Future<({Map<Reaction, int> counts, Reaction? mine})> react(String postId, Reaction? reaction) =>
      _guard(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          '/community/posts/$postId/reaction',
          data: {'reaction': reaction?.wire},
        );
        final data = res.data!;
        return (
          counts: reactionCountsFromJson(data['counts']),
          mine: reactionFromWire(data['myReaction'] as String?),
        );
      });

  Future<void> setSaved(String postId, bool saved) => _guard(
        () => _dio.put<void>('/community/posts/$postId/save', data: {'saved': saved}),
      );

  Future<({List<ScopeComment> comments, String? next})> comments(
    String postId, {
    String? cursor,
  }) =>
      _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/community/posts/$postId/comments',
          queryParameters: {'cursor': ?cursor},
        );
        final data = res.data!;
        return (
          comments: (data['data'] as List)
              .map((j) => ScopeComment.fromJson(j as Map<String, dynamic>))
              .toList(),
          next: data['nextCursor'] as String?,
        );
      });

  Future<ScopeComment> addComment(String postId, String text) => _guard(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/community/posts/$postId/comments',
          data: {'text': text},
        );
        return ScopeComment.fromJson(res.data!);
      });

  Future<void> deleteComment(String id) =>
      _guard(() => _dio.delete<void>('/community/comments/$id'));

  Future<void> report({
    required String postId,
    String? commentId,
    required ReportReason reason,
    String? details,
  }) =>
      _guard(() => _dio.post<void>('/community/reports', data: {
            'postId': postId,
            'commentId': ?commentId,
            'reason': reason.apiValue,
            if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
          }));

  Future<List<String>> blockedWords() => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/community/blocked-words');
        return (res.data!['words'] as List).whereType<String>().toList();
      });

  Future<bool> isBanned() => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/community/me');
        return res.data!['banned'] as bool? ?? false;
      });
}

final communityApiProvider = Provider<CommunityApi>(
  (ref) => CommunityApi(ref.watch(dioProvider)),
);

/// The abusive-word matcher, built once from the server's list. Falls back to
/// an empty matcher if the list can't be fetched (the server still checks).
final blockedWordsMatcherProvider = FutureProvider<BlockedWordsMatcher>((ref) async {
  try {
    return BlockedWordsMatcher(await ref.read(communityApiProvider).blockedWords());
  } catch (_) {
    return BlockedWordsMatcher(const []);
  }
});

/// Whether an admin has blocked the viewer from posting.
final communityBannedProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await ref.read(communityApiProvider).isBanned();
  } catch (_) {
    return false;
  }
});

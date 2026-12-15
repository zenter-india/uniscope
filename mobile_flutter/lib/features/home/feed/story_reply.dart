import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/chat_api.dart' show chatApiProvider;
import '../../../core/network/sessions_api.dart';
import '../../../state/auth_controller.dart';
import '../../sessions/session_list_screen.dart' show sessionsListProvider;
import 'scope_post.dart' show Reaction, ReactionX;

/// A chat that is open for messages (the same set the chat screen allows).
const _chattable = {
  SessionStatus.pending,
  SessionStatus.accepted,
  SessionStatus.ringing,
  SessionStatus.inProgress,
  SessionStatus.completed,
};

/// Whether a viewer is offered the reply bar (reactions and a message) under
/// someone's story. Replies go to a chat, so it follows who can chat with whom:
/// a student can message any mentor, a mentor can message any other mentor, and
/// a mentor can message a student only when they already share a session. Never
/// your own story, and never from the official Uniscope account.
bool canReplyToStory({
  required UserRole viewerRole,
  required bool viewerIsOfficial,
  required bool storyIsMine,
  required bool authorIsMentor,
  required bool sharesSessionWithAuthor,
}) {
  if (storyIsMine || viewerIsOfficial) return false;
  if (authorIsMentor) return true;
  return viewerRole == UserRole.mentor && sharesSessionWithAuthor;
}

/// The text of the chat message for a story reply or reaction. A story that is
/// still up travels with the message and the chat draws it above ("Reacted to
/// your story"), so the text stays as typed. A mentor's introduction is not a
/// post, so nothing is attached; the text itself then says it is about a story,
/// otherwise a bare "Backed" or "Spark" would show up in the chat unexplained.
String storyMessageText(
  String text, {
  required bool hasPost,
  required bool isReaction,
}) {
  if (hasPost) return text;
  return isReaction ? 'Reacted to a story: $text' : 'Replied to a story: $text';
}

/// Sends a story reply (or a reaction) to the story's author, in the
/// background. Finds the chat with them, or starts it when a student writes to
/// a mentor for the first time. [postId] ties the message to the story so the
/// chat can show it ("Replied to your story"); it is null for a mentor's
/// introduction, which is not a post.
///
/// Returns a message to show when it could not be sent, null when it was.
Future<String?> sendStoryReply(
  WidgetRef ref, {
  required String authorId,
  required bool authorIsMentor,
  required String? postId,
  required String text,
  Reaction? reaction,
}) async {
  final me = ref.read(authControllerProvider).user;
  if (me == null) return 'Sign in to reply.';
  try {
    final sessionId = await _chatSessionWith(
      ref,
      meId: me.id,
      meIsMentor: me.role == UserRole.mentor,
      authorId: authorId,
      authorIsMentor: authorIsMentor,
    );
    await ref
        .read(chatApiProvider)
        .sendMessage(
          sessionId,
          storyMessageText(
            text,
            hasPost: postId != null,
            isReaction: reaction != null,
          ),
          storyPostId: postId,
          storyReaction: reaction?.wire,
        );
    // A new chat, or a newer last message, belongs on the Sessions tab.
    ref.invalidate(sessionsListProvider);
    return null;
  } on DioException catch (e) {
    final data = e.response?.data;
    final message = data is Map ? data['message'] : null;
    if (message is String && message.isNotEmpty) return message;
    if (e.message != null && e.response?.statusCode == 409) return e.message;
    return 'Could not send your reply. Try again.';
  } catch (_) {
    return 'Could not send your reply. Try again.';
  }
}

/// The chat session between me and the story's author. A mentor can only reach
/// a student they already share a session with; a student or a mentor can start
/// a chat with any mentor (a chat the other mentor opened with me counts too).
Future<String> _chatSessionWith(
  WidgetRef ref, {
  required String meId,
  required bool meIsMentor,
  required String authorId,
  required bool authorIsMentor,
}) async {
  final all = await ref.read(sessionsListProvider.future);
  final existing =
      all
          .where(
            (s) =>
                s.type == 'CHAT' &&
                _chattable.contains(s.status) &&
                (authorIsMentor
                    ? (s.mentorId == authorId && s.aspirantId == meId) ||
                          (meIsMentor &&
                              s.mentorId == meId &&
                              s.aspirantId == authorId)
                    : s.aspirantId == authorId && s.mentorId == meId),
          )
          .toList()
        ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
  if (existing.isNotEmpty) return existing.first.id;

  final api = ref.read(sessionsApiProvider);
  if (!authorIsMentor) {
    // The backend finds or opens the chat with a student the mentor already
    // shares a session with, and refuses anyone else.
    return (await api.startChatWithStudent(authorId)).id;
  }
  try {
    return (await api.create(authorId, SessionKind.chat)).id;
  } on DioException catch (e) {
    // 409: a chat with this mentor is already open; find it.
    if (e.response?.statusCode != 409) rethrow;
    final again = await api.list();
    final match = again.where(
      (s) => s.mentorId == authorId && s.type == 'CHAT' && s.aspirantId == meId,
    );
    if (match.isEmpty) rethrow;
    return match.first.id;
  }
}

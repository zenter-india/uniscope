import 'package:flutter/material.dart';

import '../../../widgets/app_widgets.dart';
import 'scope_post.dart';
import 'scope_post_card.dart' show MiniLens;

// ───────────────────── Cards spaced down the feed ─────────────────────

class _SoftCard extends StatelessWidget {
  const _SoftCard({required this.color, required this.child, this.onTap});
  final Color color;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

/// The question of the day, as a quiet card between posts (when the big card
/// at the top is about something else).
class QuestionCard extends StatelessWidget {
  const QuestionCard({super.key, required this.text, required this.onAnswer});
  final String text;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    return _SoftCard(
      color: const Color(0xFFE1F5EE),
      onTap: onAnswer,
      child: Row(
        children: [
          const MiniLens(color: Color(0xFF0F6E56), size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Question of the day',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F6E56),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF04342C),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_forward_rounded, color: Color(0xFF0F6E56)),
        ],
      ),
    );
  }
}

/// A mentor who has been answering lately, with a way to their profile or a chat.
class MentorToMeetCard extends StatelessWidget {
  const MentorToMeetCard({
    super.key,
    required this.meet,
    required this.onProfile,
    required this.onChat,
  });

  final MentorToMeet meet;
  final VoidCallback onProfile;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final m = meet.mentor;
    return _SoftCard(
      color: const Color(0xFFEEEDFE),
      onTap: onProfile,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mentor to meet',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF534AB7),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AppAvatar(
                name: m.displayName,
                size: 46,
                solid: true,
                avatarUrl: m.avatarUrl,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            m.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF26215C),
                            ),
                          ),
                        ),
                        if (m.isVerified) ...[
                          const SizedBox(width: 3),
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: Color(0xFF534AB7),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      [
                        if (m.detail.isNotEmpty) m.detail,
                        meet.answers == 1
                            ? 'answered 1 question lately'
                            : 'answered ${meet.answers} questions lately',
                      ].join('  ·  '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF534AB7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton(
                onPressed: onProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF534AB7),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: const Text(
                  'View profile',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onChat,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF534AB7),
                  side: const BorderSide(color: Color(0xFF534AB7)),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: const Text(
                  'Chat',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

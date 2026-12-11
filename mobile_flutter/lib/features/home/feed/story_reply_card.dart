import 'package:flutter/material.dart';

import '../../../core/network/chat_api.dart' show StoryReplyRef;
import '../../../core/theme/app_theme.dart';
import 'reaction_badge.dart';
import 'rich_text.dart';
import 'scope_post.dart';
import 'story_moment.dart';

/// The story a chat message replies to, drawn small above the message like
/// "Replied to your story" on Instagram: a portrait thumbnail on the story's
/// own colours with the start of its text, or "Story unavailable" once the
/// story has expired or been removed.
class StoryReplyCard extends StatelessWidget {
  const StoryReplyCard({
    super.key,
    required this.story,
    required this.isMine,
    this.reaction,
  });

  final StoryReplyRef story;

  /// Whether I sent the message (the label then reads "You replied...").
  final bool isMine;

  /// Set when the message is a reaction rather than a typed reply.
  final Reaction? reaction;

  String get _label {
    final what = reaction != null ? 'reacted to' : 'replied to';
    return isMine ? 'You $what their story' : '${_cap(what)} your story';
  }

  static String _cap(String s) => s[0].toUpperCase() + s.substring(1);

  /// The words to show on the thumbnail.
  static String previewText(String raw) {
    final moment = StoryMoment.decode(raw);
    final base = moment != null
        ? (moment.line.isNotEmpty ? moment.line : moment.prompt)
        : stripRichMarkers(raw);
    return base
        .replaceAllMapped(RegExp(r'\*(.+?)\*'), (match) => match[1]!)
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final align = isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: 4),
          child: Text(
            _label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            story.available ? _thumbnail() : _gone(),
            if (reaction != null)
              Positioned(
                right: -8,
                bottom: -8,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: ReactionBadge(reaction!, size: 26),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _gone() => Container(
    width: 96,
    height: 150,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
    child: const Text(
      'Story unavailable',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 12,
        color: AppColors.textMuted,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _thumbnail() {
    final packed = story.theme ?? 0;
    final base = kScopeThemes[effectiveTheme(PostType.story, themeOf(packed))];
    final i = inkOf(packed);
    final c = i > 0 && i < kInkChoices.length ? kInkChoices[i].color : null;
    final theme = c == null ? base : base.withInk(c);
    final colors = theme.colors;
    return Container(
      width: 96,
      height: 150,
      padding: const EdgeInsets.all(10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors.length == 1 ? [colors.first, colors.first] : colors,
        ),
      ),
      child: Text(
        previewText(story.text ?? ''),
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.25,
          fontWeight: FontWeight.w700,
          color: theme.ink,
        ),
      ),
    );
  }
}

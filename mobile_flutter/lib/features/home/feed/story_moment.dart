/// A Uniscope story is a "campus moment", not a text post: a prompt ("Mess food
/// rating"), a mood emoji, an optional star rating and one short line, on a
/// colour. It is saved as an ordinary story post whose text carries those
/// parts, so no new server fields are needed. A story posted before this
/// existed has no tag and is shown as plain text.
class StoryPrompt {
  const StoryPrompt(this.label, this.emoji, {this.rated = false});

  final String label;

  /// The emoji the prompt starts with.
  final String emoji;

  /// Shows a 1 to 5 star rating (food, hostel, study spot).
  final bool rated;
}

const _mentorPrompts = <StoryPrompt>[
  StoryPrompt('Today at my campus', '🏫'),
  StoryPrompt('Mess food rating', '🍛', rated: true),
  StoryPrompt('Hostel vibe', '🛏️', rated: true),
  StoryPrompt('Study spot of the day', '📖', rated: true),
  StoryPrompt('Exam week mood', '😵'),
  StoryPrompt('One thing I wish I knew', '💡'),
];

const _aspirantPrompts = <StoryPrompt>[
  StoryPrompt('Today I am preparing', '📚'),
  StoryPrompt('My counselling mood', '🤞'),
  StoryPrompt('My dream college', '🎯'),
  StoryPrompt('Question for mentors', '❓'),
  StoryPrompt('Exam week mood', '😵'),
  StoryPrompt('Small win today', '🎉'),
];

/// The prompts offered to a person, first the ones that fit their role.
List<StoryPrompt> storyPromptsFor({required bool mentor}) =>
    mentor ? _mentorPrompts : _aspirantPrompts;

/// Moods to put on a story.
const kStoryMoods = ['😀', '😎', '🥹', '😅', '😵', '🔥', '💪', '🤞'];

const kStoryLineMax = 200;

class StoryMoment {
  const StoryMoment({
    required this.prompt,
    required this.emoji,
    this.stars = 0,
    this.line = '',
  });

  final String prompt;
  final String emoji;

  /// 0 when there is no rating.
  final int stars;
  final String line;

  static const _tag = '~m~';

  String encode() => '$_tag$emoji|$stars|$prompt\n$line'.trimRight();

  /// The moment inside a story post's text, or null for an older plain story.
  static StoryMoment? decode(String text) {
    if (!text.startsWith(_tag)) return null;
    final rest = text.substring(_tag.length);
    final nl = rest.indexOf('\n');
    final head = nl < 0 ? rest : rest.substring(0, nl);
    final line = nl < 0 ? '' : rest.substring(nl + 1).trim();
    final parts = head.split('|');
    if (parts.length < 3) return null;
    return StoryMoment(
      emoji: parts[0],
      stars: (int.tryParse(parts[1]) ?? 0).clamp(0, 5),
      prompt: parts.sublist(2).join('|'),
      line: line,
    );
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/story_moment.dart';

void main() {
  test('a campus moment survives being saved and read back', () {
    const m = StoryMoment(
      prompt: 'Mess food rating',
      emoji: '🍛',
      stars: 4,
      line: 'Dal is great, rice not so much',
    );
    final back = StoryMoment.decode(m.encode())!;
    expect(back.prompt, 'Mess food rating');
    expect(back.emoji, '🍛');
    expect(back.stars, 4);
    expect(back.line, 'Dal is great, rice not so much');
  });

  test('a moment with no line and no stars still reads back', () {
    final back = StoryMoment.decode(
      const StoryMoment(prompt: 'Exam week mood', emoji: '😵').encode(),
    )!;
    expect(back.prompt, 'Exam week mood');
    expect(back.stars, 0);
    expect(back.line, '');
  });

  test('a story can be just your own words, with no prompt, mood or stars', () {
    final back = StoryMoment.decode(
      const StoryMoment(
        prompt: '',
        emoji: '',
        line: 'Counselling day 1!',
      ).encode(),
    )!;
    expect(back.prompt, '');
    expect(back.emoji, '');
    expect(back.stars, 0);
    expect(back.line, 'Counselling day 1!');
  });

  test('a story can be just a mood', () {
    final back = StoryMoment.decode(
      const StoryMoment(prompt: '', emoji: '🔥').encode(),
    )!;
    expect(back.emoji, '🔥');
    expect(back.line, '');
  });

  test('an older plain story is not a moment', () {
    expect(
      StoryMoment.decode('Joined MBBS last year, ask me anything'),
      isNull,
    );
  });

  test(
    'every prompt has an emoji and the rated ones are food, hostel, study',
    () {
      for (final mentor in [true, false]) {
        final prompts = storyPromptsFor(mentor: mentor);
        expect(prompts, isNotEmpty);
        expect(prompts.every((p) => p.emoji.isNotEmpty), isTrue);
      }
      expect(
        storyPromptsFor(mentor: true).where((p) => p.rated).map((p) => p.label),
        ['Mess food rating', 'Hostel vibe', 'Study spot of the day'],
      );
    },
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart';

void main() {
  _effectiveThemeTests();
  group('post type looks', () {
    test('every kind has its own accent and its own starting theme', () {
      final accents = PostType.values.map((t) => t.accent).toSet();
      final themes = PostType.values.map((t) => t.defaultTheme).toSet();
      expect(accents.length, PostType.values.length);
      expect(themes.length, PostType.values.length);
      for (final t in PostType.values) {
        expect(t.defaultTheme, inInclusiveRange(0, kScopeThemes.length - 1));
      }
    });

    test('a tip is compact, the others have room', () {
      expect(PostType.tip.canvasMinHeight, 0);
      expect(PostType.insight.canvasMinHeight, greaterThan(100));
    });
  });
}

void _effectiveThemeTests() {
  group('effective theme of a saved post', () {
    test('the old default (0) takes the kind colour, except for Ask', () {
      expect(effectiveTheme(PostType.tip, 0), PostType.tip.defaultTheme);
      expect(effectiveTheme(PostType.poll, 0), PostType.poll.defaultTheme);
      expect(effectiveTheme(PostType.ask, 0), 0);
    });

    test('an author pick (1-6) is kept', () {
      expect(effectiveTheme(PostType.tip, 6), 6);
      expect(effectiveTheme(PostType.story, 3), 3);
    });
  });
}

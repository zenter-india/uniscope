import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

ScopePost _post(PostType type, int theme) => ScopePost(
  id: 'p1',
  type: type,
  text: 'hello',
  createdAt: DateTime(2026, 12, 8),
  author: const CommunityAuthor(
    id: 'a1',
    displayName: 'Anu',
    role: 'MENTOR',
    detail: '',
  ),
  theme: theme,
);

void main() {
  test('a card theme and a text colour pack into one number and come back', () {
    for (var t = 0; t < kScopeThemes.length; t++) {
      for (var i = 0; i < kInkChoices.length; i++) {
        final packed = packTheme(t, i);
        expect(themeOf(packed), t);
        expect(inkOf(packed), i);
      }
    }
  });

  test('the largest packed number stays within what the server accepts', () {
    expect(
      packTheme(kScopeThemes.length - 1, kInkChoices.length - 1),
      lessThanOrEqualTo(79), // colour + theme only; the font adds up to 399
    );
    expect(kScopeThemes.length, lessThanOrEqualTo(kThemePackBase));
  });

  test('a picked text colour replaces the theme colour on the post', () {
    final plain = _post(PostType.insight, 3).scopeTheme;
    final coral = _post(PostType.insight, packTheme(3, 5)).scopeTheme;
    expect(coral.ink, kInkChoices[5].color);
    expect(coral.colors, plain.colors);
  });

  test('Auto keeps the theme text colour', () {
    final plain = _post(PostType.insight, 3).scopeTheme;
    expect(_post(PostType.insight, packTheme(3, 0)).scopeTheme.ink, plain.ink);
  });

  test(
    'a kind with no theme chosen still gets its own colour with a text colour',
    () {
      final kindDefault = _post(PostType.insight, 0).scopeTheme;
      final withInk = _post(PostType.insight, packTheme(0, 2)).scopeTheme;
      expect(withInk.colors, kindDefault.colors);
      expect(withInk.ink, kInkChoices[2].color);
    },
  );
}

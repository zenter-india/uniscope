import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/rich_text.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

TextEditingValue _sel(String text, int a, int b) => TextEditingValue(
  text: text,
  selection: TextSelection(baseOffset: a, extentOffset: b),
);

/// The (text, size) of each run a text draws as, with no marks shown.
List<(String, double?)> _runs(String text, {double base = 23}) => [
  for (final s in scopeSpans(
    text,
    TextStyle(fontSize: base),
    kScopeThemes.first,
  ))
    ((s as TextSpan).text!, s.style?.fontSize),
];

void main() {
  group('sizing selected words', () {
    test('only the selected word changes size, the rest stays', () {
      // "hello big world": select "big"
      final v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        8,
        kDefaultSizeLevel,
      );
      final runs = _runs(v.text);
      expect(runs.map((r) => r.$1).join(), 'hello big world');
      expect(runs[0], ('hello ', 23.0));
      expect(runs[1], ('big', sizePx(8)));
      expect(runs[2], (' world', 23.0));
    });

    test('different words can have different sizes', () {
      var v = applySizeToSelection(
        _sel('one two three', 0, 3),
        1,
        kDefaultSizeLevel,
      );
      // "three" is now at offset 4 + markers; find it by searching the text.
      final i = v.text.indexOf('three');
      v = applySizeToSelection(_sel(v.text, i, i + 5), 9, kDefaultSizeLevel);
      final runs = _runs(v.text);
      expect(runs.firstWhere((r) => r.$1 == 'one').$2, sizePx(1));
      expect(runs.firstWhere((r) => r.$1 == 'two' || r.$1 == ' two ').$2, 23.0);
      expect(runs.firstWhere((r) => r.$1 == 'three').$2, sizePx(9));
    });

    test('the selection still covers the same words afterwards', () {
      final v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        7,
        kDefaultSizeLevel,
      );
      final picked = v.text.substring(v.selection.start, v.selection.end);
      expect(stripRichMarkers(picked), 'big');
      expect(sizeAtSelection(v, kDefaultSizeLevel), 7);
    });

    test('resizing the same words again replaces their size', () {
      var v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        7,
        kDefaultSizeLevel,
      );
      v = applySizeToSelection(v, 2, kDefaultSizeLevel);
      final runs = _runs(v.text);
      expect(runs.where((r) => r.$1 == 'big').single.$2, sizePx(2));
      // No leftover empty runs.
      expect(v.text.codeUnits.where(isRichMarker).length, 2);
    });

    test('choosing the base size takes the words back to plain text', () {
      var v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        7,
        kDefaultSizeLevel,
      );
      v = applySizeToSelection(v, kDefaultSizeLevel, kDefaultSizeLevel);
      expect(v.text, 'hello big world');
    });
  });

  group('sizing the whole text', () {
    test('drops every per-word size so all words match', () {
      var v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        9,
        kDefaultSizeLevel,
      );
      v = applyUniformSize(v);
      expect(v.text, 'hello big world');
    });

    test('keeps the cursor on the same letter', () {
      final v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        9,
        kDefaultSizeLevel,
      );
      final after = applyUniformSize(
        v.copyWith(selection: TextSelection.collapsed(offset: v.text.length)),
      );
      expect(after.selection.baseOffset, 'hello big world'.length);
    });
  });

  group('the text limits', () {
    test('size characters do not count as text', () {
      final v = applySizeToSelection(
        _sel('hello big world', 6, 9),
        9,
        kDefaultSizeLevel,
      );
      expect(visibleLength(v.text), 'hello big world'.length);
      expect(plainPostText(v.text), 'hello big world');
    });

    test('Backspace over an invisible character deletes the letter instead', () {
      final marked = applySizeToSelection(
        _sel('hello big world', 6, 9),
        9,
        kDefaultSizeLevel,
      ).text;
      // The cursor sits just after the closing character; Backspace removes it.
      final close = marked.indexOf(String.fromCharCode(kRichClose));
      final old = TextEditingValue(
        text: marked,
        selection: TextSelection.collapsed(offset: close + 1),
      );
      final next = TextEditingValue(
        text: marked.replaceRange(close, close + 1, ''),
        selection: TextSelection.collapsed(offset: close),
      );
      final out = RichInputFormatter(
        maxVisible: 280,
      ).formatEditUpdate(old, next);
      expect(stripRichMarkers(out.text), 'hello bi world');
    });

    test('typing past the limit is refused', () {
      final f = RichInputFormatter(maxVisible: 5);
      const old = TextEditingValue(text: 'abcde');
      expect(
        f.formatEditUpdate(old, const TextEditingValue(text: 'abcdef')),
        old,
      );
    });
  });

  group('saved values', () {
    test('old S / M / L posts map to the nearest levels', () {
      expect(sizeLevelFromWire('S'), 2);
      expect(sizeLevelFromWire('M'), kDefaultSizeLevel);
      expect(sizeLevelFromWire('L'), 6);
      expect(sizeLevelFromWire('7'), 7);
      expect(sizeLevelFromWire(null), kDefaultSizeLevel);
      expect(sizeLevelFromWire('nonsense'), kDefaultSizeLevel);
    });

    test('the font rides in the theme number without changing the rest', () {
      for (final font in PostFont.values) {
        final packed = packTheme(6, 7, font.index);
        expect(themeOf(packed), 6);
        expect(inkOf(packed), 7);
        expect(fontOf(packed), font.index);
        expect(packed, lessThanOrEqualTo(399)); // the backend's MAX_THEME
      }
    });
  });

  test('every font in the picker has its font file declared', () {
    for (final f in PostFont.values.skip(1)) {
      expect(f.family, isNotNull);
      expect(f.weight, isNotNull);
    }
    expect(PostFont.classic.family, isNull);
  });
}

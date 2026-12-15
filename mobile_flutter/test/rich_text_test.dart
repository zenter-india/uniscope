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

/// The (text, weight) of each run a text draws as, with no marks shown.
List<(String, FontWeight?)> _weights(
  String text, {
  FontWeight base = FontWeight.w300,
}) => [
  for (final s in scopeSpans(
    text,
    TextStyle(fontSize: 23, fontWeight: base),
    kScopeThemes.first,
  ))
    ((s as TextSpan).text!, s.style?.fontWeight),
];

String _marker(int unit) => String.fromCharCode(unit);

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

  group('bolding selected words', () {
    test('only the selected word is bold, in any font weight', () {
      final v = applyBoldToSelection(_sel('hello big world', 6, 9), true);
      final runs = _weights(v.text);
      expect(runs.map((r) => r.$1).join(), 'hello big world');
      expect(runs[0], ('hello ', FontWeight.w300));
      expect(runs[1], ('big', boldWeightOf(FontWeight.w300)));
      expect(runs[2], (' world', FontWeight.w300));
      expect(boldWeightOf(FontWeight.w300), isNot(FontWeight.w300));
    });

    test('bold is one clear step heavier than the text around it', () {
      expect(boldWeightOf(FontWeight.w300), FontWeight.w700);
      expect(boldWeightOf(FontWeight.w400), FontWeight.w700);
      expect(boldWeightOf(FontWeight.w600), FontWeight.w800); // Classic
      expect(boldWeightOf(FontWeight.w700), FontWeight.w900); // Typewriter
      expect(boldWeightOf(null), FontWeight.w700);
    });

    test('words stay selected, so a second tap turns bold off again', () {
      final on = applyBoldToSelection(_sel('hello big world', 6, 9), true);
      expect(on.text.substring(on.selection.start, on.selection.end), 'big');
      expect(boldAtSelection(on), isTrue);
      final off = applyBoldToSelection(on, false);
      expect(off.text, 'hello big world');
      expect(boldAtSelection(off), isFalse);
    });

    test(
      'boldAtSelection is null with nothing selected, false if any is plain',
      () {
        expect(boldAtSelection(_sel('hello', 2, 2)), isNull);
        final v = applyBoldToSelection(_sel('hello big world', 6, 9), true);
        expect(boldAtSelection(v), isTrue);
        // A selection reaching past the bold word is not all bold.
        final wide = v.copyWith(
          selection: TextSelection(baseOffset: 0, extentOffset: v.text.length),
        );
        expect(boldAtSelection(wide), isFalse);
      },
    );

    test('bold and size sit on the same words without undoing each other', () {
      var v = applyBoldToSelection(_sel('hello big world', 6, 9), true);
      v = applySizeToSelection(v, 8, kDefaultSizeLevel);
      expect(_runs(v.text)[1], ('big', sizePx(8)));
      expect(boldAtSelection(v), isTrue);
      // ...and the other way round.
      var w = applySizeToSelection(
        _sel('hello big world', 6, 9),
        8,
        kDefaultSizeLevel,
      );
      w = applyBoldToSelection(w, true);
      expect(_runs(w.text)[1], ('big', sizePx(8)));
      expect(_weights(w.text)[1].$2, boldWeightOf(FontWeight.w300));
      expect(stripRichMarkers(w.text), 'hello big world');
    });

    test('resizing the whole text keeps the bold words bold', () {
      var v = applyBoldToSelection(_sel('hello big world', 6, 9), true);
      v = applySizeToSelection(v, 9, kDefaultSizeLevel);
      final after = applyUniformSize(v);
      expect(stripRichMarkers(after.text), 'hello big world');
      expect(_runs(after.text).every((r) => r.$2 == 23.0), isTrue);
      expect(
        _weights(after.text).firstWhere((r) => r.$1 == 'big').$2,
        boldWeightOf(FontWeight.w300),
      );
    });

    test('resizing the whole text keeps the cursor on the same letter', () {
      final v = applyBoldToSelection(_sel('hello big world', 6, 9), true);
      final after = applyUniformSize(
        v.copyWith(selection: TextSelection.collapsed(offset: v.text.length)),
      );
      expect(
        stripRichMarkers(after.text.substring(0, after.selection.baseOffset)),
        'hello big world',
      );
    });

    test('bolding two neighbouring words in two steps makes one run', () {
      var v = applyBoldToSelection(_sel('one two three', 0, 3), true);
      final i = v.text.indexOf(' two');
      v = applyBoldToSelection(_sel(v.text, i, i + 4), true);
      expect(
        v.text.codeUnits.where((u) => u == kRichBoldPlain).length,
        1,
        reason: 'joined into a single bold run',
      );
      expect(normalizeRich(v.text), v.text);
    });

    test('bold characters are not text', () {
      final v = applyBoldToSelection(_sel('hello big world', 6, 9), true);
      expect(visibleLength(v.text), 'hello big world'.length);
      expect(plainPostText(v.text), 'hello big world');
      expect(richVisibleLength(v.text), 'hello big world'.length);
      expect(stripRichMarkers(v.text).codeUnits.any(isRichMarker), isFalse);
    });

    test('bold does not change how the text is scaled to fit', () {
      final plain = textFitFactor('x' * 280, 23, sizePx, kPostTextBudget);
      final bold = applyBoldToSelection(_sel('x' * 280, 0, 280), true);
      expect(textFitFactor(bold.text, 23, sizePx, kPostTextBudget), plain);
    });

    test('the saved form: what the server and older apps will see', () {
      // Bold at the normal size: U+E01A ... U+E00A.
      final v = applyBoldToSelection(_sel('a big b', 2, 5), true);
      expect(v.text, 'a ${_marker(0xE01A)}big${_marker(0xE00A)} b');
      // Bold at size level 3: U+E010 + 3.
      final w = applyBoldToSelection(
        applySizeToSelection(_sel('a big b', 2, 5), 3, kDefaultSizeLevel),
        true,
      );
      expect(w.text, 'a ${_marker(0xE013)}big${_marker(0xE00A)} b');
      // Size alone is written exactly as before bold existed: U+E000 + 3.
      final x = applySizeToSelection(
        _sel('a big b', 2, 5),
        3,
        kDefaultSizeLevel,
      );
      expect(x.text, 'a ${_marker(0xE003)}big${_marker(0xE00A)} b');
    });

    test('posts saved before bold existed still read the same', () {
      final old = 'a ${_marker(0xE008)}big${_marker(0xE00A)} b';
      expect(_runs(old)[1], ('big', sizePx(8)));
      expect(_weights(old)[1].$2, FontWeight.w300);
      expect(normalizeRich(old), old);
    });

    test('an older whole-post bold can be turned into bold words', () {
      final all = applyBoldToAll(_sel('hello big world', 6, 9));
      expect(stripRichMarkers(all.text), 'hello big world');
      expect(boldAtSelection(all), isTrue);
      // The selection still covers "big", and one tap makes only it plain.
      expect(all.text.substring(all.selection.start, all.selection.end), 'big');
      final one = applyBoldToSelection(all, false);
      final runs = _weights(one.text);
      expect(runs.firstWhere((r) => r.$1 == 'big').$2, FontWeight.w300);
      expect(
        runs.firstWhere((r) => r.$1.contains('hello')).$2,
        boldWeightOf(FontWeight.w300),
      );
    });

    test('Backspace over a bold marker deletes the letter instead', () {
      final marked = applyBoldToSelection(
        _sel('hello big world', 6, 9),
        true,
      ).text;
      final close = marked.indexOf(_marker(kRichClose));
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

    test('with nothing selected, bolding changes nothing', () {
      final v = _sel('hello', 3, 3);
      expect(applyBoldToSelection(v, true), v);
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

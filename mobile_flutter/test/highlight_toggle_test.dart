import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/rich_text.dart';

TextEditingValue _sel(String text, int a, int b) => TextEditingValue(
  text: text,
  selection: TextSelection(baseOffset: a, extentOffset: b),
);

/// Selects [word] (the first time it appears) in [text].
TextEditingValue _pick(String text, String word) {
  final i = text.indexOf(word);
  expect(i, greaterThanOrEqualTo(0), reason: '"$word" is not in "$text"');
  return _sel(text, i, i + word.length);
}

String _selected(TextEditingValue v) =>
    v.text.substring(v.selection.start, v.selection.end);

void main() {
  group('highlight toggle', () {
    test('highlights plain words', () {
      final r = toggleHighlightInSelection(_pick('should work well', 'work'))!;
      expect(r.text, 'should *work* well');
      expect(_selected(r), 'work');
    });

    test('removes the highlight when every selected word has it', () {
      final r = toggleHighlightInSelection(
        _pick('*should work* better', 'should work'),
      )!;
      expect(r.text, 'should work better');
      expect(_selected(r), 'should work');
    });

    test('selecting the stars too still removes the highlight', () {
      const t = '*should work* better';
      final r = toggleHighlightInSelection(_sel(t, 0, 13))!;
      expect(r.text, 'should work better');
    });

    test('never wraps highlighted words a second time', () {
      // The old button turned this into `**should work* better*`.
      final r = toggleHighlightInSelection(
        _pick('*should work* better', 'should work'),
      )!;
      expect(r.text.contains('**'), isFalse);
      expect(r.text.contains('*'), isFalse);
    });

    test('only the selected part of a highlighted phrase changes', () {
      final r = toggleHighlightInSelection(
        _pick('*should work well*', 'work'),
      )!;
      expect(r.text, '*should* work *well*');
      expect(_selected(r), 'work');
    });

    test('the first word of a phrase can be un-highlighted on its own', () {
      final r = toggleHighlightInSelection(
        _pick('*should work well*', 'should'),
      )!;
      expect(r.text, 'should *work well*');
    });

    test('a stretch that is only partly highlighted gets highlighted', () {
      const t = '*should* work better';
      final r = toggleHighlightInSelection(
        _sel(t, t.indexOf('should'), t.indexOf('work') + 4),
      )!;
      expect(r.text, '*should work* better');
      expect(_selected(r), 'should work');
    });

    test('highlighting right next to a highlight joins them', () {
      final r = toggleHighlightInSelection(_pick('*ab*cd ef', 'cd'))!;
      expect(r.text, '*abcd* ef');
      expect(r.text.contains('**'), isFalse);
    });

    test('a space between two highlights keeps them separate', () {
      final r = toggleHighlightInSelection(
        _pick('*should* work better', 'work'),
      )!;
      expect(r.text, '*should* *work* better');
    });

    test('two toggles in a row are a round trip', () {
      const t = 'a good plan works';
      final on = toggleHighlightInSelection(_pick(t, 'good plan'))!;
      expect(on.text, 'a *good plan* works');
      final off = toggleHighlightInSelection(on)!;
      expect(off.text, t);
      expect(_selected(off), 'good plan');
    });

    test('spaces at the ends of the selection are left out', () {
      final r = toggleHighlightInSelection(_sel('a good plan', 1, 7))!;
      expect(r.text, 'a *good* plan');
    });

    test('a selection across a line break highlights each line', () {
      final r = toggleHighlightInSelection(_sel('one\ntwo', 0, 7))!;
      expect(r.text, '*one*\n*two*');
    });

    test('nothing to do for no selection, or only spaces', () {
      expect(toggleHighlightInSelection(_sel('a b', 1, 1)), isNull);
      expect(toggleHighlightInSelection(_sel('a   b', 1, 4)), isNull);
      expect(highlightAtSelection(_sel('a   b', 1, 4)), isNull);
    });

    test('a lone star typed by the user is left alone and never paired', () {
      final r = toggleHighlightInSelection(_pick('2 * 3 is six', 'is six'))!;
      expect(r.text, '2 * 3 *is six*');
    });

    test('keeps bold and size characters in place', () {
      final bold = String.fromCharCode(kRichBoldPlain);
      final close = String.fromCharCode(kRichClose);
      final t = 'say ${bold}loud$close words';
      final r = toggleHighlightInSelection(_pick(t, 'loud'))!;
      expect(stripRichMarkers(r.text), 'say *loud* words');
      final back = toggleHighlightInSelection(r)!;
      expect(back.text, t);
    });

    test('highlightAtSelection says which way the button will go', () {
      expect(highlightAtSelection(_pick('*a b* c', 'a b')), isTrue);
      expect(highlightAtSelection(_pick('*a b* c', 'b* c')), isFalse);
      expect(highlightAtSelection(_pick('plain text', 'plain')), isFalse);
    });
  });
}

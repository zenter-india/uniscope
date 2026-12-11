import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Rich text for posts and stories: a font for the whole card, and a size and
/// bold for the whole text or for single words.
///
/// Nothing new is stored on the server. A run of words with its own size or
/// bold is saved inside the text itself, wrapped in two invisible private-use
/// characters. The first one opens the run and says what the run is:
///   U+E000..U+E009  a size run (the character says which of the 10 sizes)
///   U+E010..U+E019  a bold run at that size level
///   U+E01A          a bold run at the normal size
/// and U+E00A closes any of them. They are never shown, never counted as text,
/// and are stripped before the word check on the server (which strips the
/// whole U+E000..U+E01F range, so it must be deployed before this ships).
///
/// Apps from before bold existed do not know U+E010..U+E01A: they show those
/// characters as empty boxes. Size runs are unchanged, so old posts read the
/// same everywhere.

const kRichOpenBase = 0xE000;
const kRichClose = 0xE00A;
const kRichBoldBase = 0xE010;
const kRichBoldPlain = 0xE01A;

bool isRichMarker(int unit) =>
    (unit >= kRichOpenBase && unit <= kRichClose) ||
    (unit >= kRichBoldBase && unit <= kRichBoldPlain);

/// What a run of characters looks like: its own size level (null = the base
/// size) and whether it is bold.
typedef RichRun = ({int? level, bool bold});

const RichRun kPlainRun = (level: null, bold: false);

/// The run a marker starts. The closing marker ends a run, so it gives the
/// plain one.
RichRun richRunOf(int unit) {
  if (unit >= kRichOpenBase && unit < kRichClose) {
    return (level: unit - kRichOpenBase, bold: false);
  }
  if (unit >= kRichBoldBase && unit < kRichBoldPlain) {
    return (level: unit - kRichBoldBase, bold: true);
  }
  if (unit == kRichBoldPlain) return (level: null, bold: true);
  return kPlainRun;
}

int _openerOf(RichRun r) {
  if (r.bold) {
    return r.level == null ? kRichBoldPlain : kRichBoldBase + r.level!;
  }
  return kRichOpenBase + r.level!;
}

/// The weight bold words are drawn at, one clear step above the text around
/// them. The card fonts each bundle a single weight, so on those the engine
/// thickens the letters itself.
FontWeight boldWeightOf(FontWeight? w) {
  final v = w?.value ?? 400;
  if (v >= 700) return FontWeight.w900;
  if (v >= 600) return FontWeight.w800;
  return FontWeight.w700;
}

/// Most characters the server stores (the formatting characters count here,
/// not toward the visible limit).
const kMaxSavedChars = 400;

/// The ten text sizes the bar offers, smallest first.
const kSizeLevels = 10;

/// The size a post starts with (the old "M").
const kDefaultSizeLevel = 4;

const _sizePx = <double>[14, 16, 18, 20, 23, 26, 30, 34, 38, 44];

/// Font size, in pixels, of a size level on a post card.
double sizePx(int level) => _sizePx[level.clamp(0, kSizeLevels - 1)];

/// Older posts saved S / M / L; newer ones save the level, 0 to 9.
int sizeLevelFromWire(String? s) {
  switch (s) {
    case 'S':
      return 2;
    case 'M':
    case null:
      return kDefaultSizeLevel;
    case 'L':
      return 6;
  }
  final n = int.tryParse(s);
  return n == null ? kDefaultSizeLevel : n.clamp(0, kSizeLevels - 1);
}

String sizeLevelToWire(int level) => '${level.clamp(0, kSizeLevels - 1)}';

/// The five card fonts, in the order Instagram lists its first five story
/// fonts. Classic is the app's own look, so posts made before fonts existed
/// still read exactly as they did.
enum PostFont { classic, modern, neon, typewriter, strong }

extension PostFontX on PostFont {
  String get label => switch (this) {
    PostFont.classic => 'Classic',
    PostFont.modern => 'Modern',
    PostFont.neon => 'Neon',
    PostFont.typewriter => 'Typewriter',
    PostFont.strong => 'Strong',
  };

  /// Null for Classic: the app's normal font.
  String? get family => switch (this) {
    PostFont.classic => null,
    PostFont.modern => 'PostModern',
    PostFont.neon => 'PostNeon',
    PostFont.typewriter => 'PostTypewriter',
    PostFont.strong => 'PostStrong',
  };

  /// The one weight each bundled font file has; null for Classic, which keeps
  /// the bold switch.
  FontWeight? get weight => switch (this) {
    PostFont.classic => null,
    PostFont.modern => FontWeight.w300,
    PostFont.neon => FontWeight.w400,
    PostFont.typewriter => FontWeight.w700,
    PostFont.strong => FontWeight.w400,
  };
}

PostFont postFontAt(int i) =>
    PostFont.values[i.clamp(0, PostFont.values.length - 1)];

// -- Reading and writing the runs ---------------------------------------------

/// One character at a time, each with its size level (null = the base size)
/// and whether it is bold. Characters are UTF-16 code units, the same unit text
/// selections use.
class _Cells {
  _Cells(this.units, this.levels, this.bolds);
  final List<int> units;
  final List<int?> levels;
  final List<bool> bolds;
  int get length => units.length;
}

_Cells _parse(String text) {
  final units = <int>[];
  final levels = <int?>[];
  final bolds = <bool>[];
  var cur = kPlainRun;
  for (final u in text.codeUnits) {
    if (isRichMarker(u)) {
      cur = richRunOf(u);
    } else {
      units.add(u);
      levels.add(cur.level);
      bolds.add(cur.bold);
    }
  }
  return _Cells(units, levels, bolds);
}

/// The text written back out, with [offsets]: where each character landed
/// (and, last, the end), so a selection can follow its characters.
({String text, List<int> offsets}) _write(_Cells c) {
  final b = StringBuffer();
  final offsets = <int>[];
  var len = 0;
  var cur = kPlainRun;
  void put(int u) {
    b.writeCharCode(u);
    len++;
  }

  for (var i = 0; i < c.length; i++) {
    final next = (level: c.levels[i], bold: c.bolds[i]);
    if (next != cur) {
      if (cur != kPlainRun) put(kRichClose);
      if (next != kPlainRun) put(_openerOf(next));
      cur = next;
    }
    offsets.add(len);
    put(c.units[i]);
  }
  offsets.add(len);
  if (cur != kPlainRun) put(kRichClose);
  return (text: b.toString(), offsets: offsets);
}

/// The text with the size characters removed.
String stripRichMarkers(String text) =>
    String.fromCharCodes(text.codeUnits.where((u) => !isRichMarker(u)));

/// Tidies the size runs (drops empty ones, joins neighbours) before saving.
String normalizeRich(String text) => _write(_parse(text)).text;

int _plainCount(String text, int offset) {
  var n = 0;
  final end = offset.clamp(0, text.length);
  for (var i = 0; i < end; i++) {
    if (!isRichMarker(text.codeUnitAt(i))) n++;
  }
  return n;
}

/// The size of the selected words (the first one if they differ), or null when
/// nothing is selected.
int? sizeAtSelection(TextEditingValue v, int base) {
  final s = v.selection;
  if (!s.isValid || s.isCollapsed) return null;
  final c = _parse(v.text);
  final a = _plainCount(v.text, math.min(s.baseOffset, s.extentOffset));
  if (a >= c.length) return null;
  return c.levels[a] ?? base;
}

/// Gives the selected words [level]. Words already at [base] go back to being
/// plain text, so choosing the base size never leaves empty runs behind.
TextEditingValue applySizeToSelection(TextEditingValue v, int level, int base) {
  final s = v.selection;
  if (!s.isValid || s.isCollapsed) return v;
  final c = _parse(v.text);
  final a = _plainCount(v.text, math.min(s.baseOffset, s.extentOffset));
  final b = _plainCount(v.text, math.max(s.baseOffset, s.extentOffset));
  if (a >= b) return v;
  for (var i = a; i < b && i < c.length; i++) {
    c.levels[i] = level == base ? null : level;
  }
  final w = _write(c);
  final end = math.min(b, c.length) - 1;
  return TextEditingValue(
    text: w.text,
    selection: TextSelection(
      baseOffset: w.offsets[a],
      extentOffset: w.offsets[end] + 1,
    ),
  );
}

/// Where [offset] of the old text sits in the text just written from [cells],
/// so a selection keeps pointing at the same characters.
int _followOffset(
  String oldText,
  int offset,
  _Cells cells,
  List<int> offsets,
) => offsets[_plainCount(oldText, offset).clamp(0, cells.length)];

/// Makes every word the same size again: drops the size runs. Bold stays.
TextEditingValue applyUniformSize(TextEditingValue v) {
  final c = _parse(v.text);
  for (var i = 0; i < c.length; i++) {
    c.levels[i] = null;
  }
  final w = _write(c);
  final s = v.selection;
  return TextEditingValue(
    text: w.text,
    selection: s.isValid
        ? TextSelection(
            baseOffset: _followOffset(v.text, s.baseOffset, c, w.offsets),
            extentOffset: _followOffset(v.text, s.extentOffset, c, w.offsets),
          )
        : const TextSelection.collapsed(offset: -1),
  );
}

/// Whether every selected character is bold, or null when nothing is selected.
bool? boldAtSelection(TextEditingValue v) {
  final s = v.selection;
  if (!s.isValid || s.isCollapsed) return null;
  final c = _parse(v.text);
  final a = _plainCount(v.text, math.min(s.baseOffset, s.extentOffset));
  final b = math.min(
    _plainCount(v.text, math.max(s.baseOffset, s.extentOffset)),
    c.length,
  );
  if (a >= b) return null;
  for (var i = a; i < b; i++) {
    if (!c.bolds[i]) return false;
  }
  return true;
}

/// Makes the selected words bold, or plain again, and keeps them selected.
/// Their sizes are not touched.
TextEditingValue applyBoldToSelection(TextEditingValue v, bool bold) {
  final s = v.selection;
  if (!s.isValid || s.isCollapsed) return v;
  final c = _parse(v.text);
  final a = _plainCount(v.text, math.min(s.baseOffset, s.extentOffset));
  final b = math.min(
    _plainCount(v.text, math.max(s.baseOffset, s.extentOffset)),
    c.length,
  );
  if (a >= b) return v;
  for (var i = a; i < b; i++) {
    c.bolds[i] = bold;
  }
  final w = _write(c);
  return TextEditingValue(
    text: w.text,
    selection: TextSelection(
      baseOffset: w.offsets[a],
      extentOffset: w.offsets[b - 1] + 1,
    ),
  );
}

/// Makes every word bold. Posts made before words could be bolded one by one
/// were bold or plain as a whole; this writes the bold ones' look into the
/// text so single words can then be changed.
TextEditingValue applyBoldToAll(TextEditingValue v) {
  final c = _parse(v.text);
  for (var i = 0; i < c.length; i++) {
    c.bolds[i] = true;
  }
  final w = _write(c);
  final s = v.selection;
  return TextEditingValue(
    text: w.text,
    selection: s.isValid
        ? TextSelection(
            baseOffset: _followOffset(v.text, s.baseOffset, c, w.offsets),
            extentOffset: _followOffset(v.text, s.extentOffset, c, w.offsets),
          )
        : const TextSelection.collapsed(offset: -1),
  );
}

/// Characters a reader sees (the highlight stars and size characters are
/// formatting, not text).
int richVisibleLength(String text) =>
    text.codeUnits.where((u) => u != 0x2A /* * */ && !isRichMarker(u)).length;

/// Keeps typing inside the limits, and makes Backspace behave: the size
/// characters are invisible, so deleting one on its own would look like
/// nothing happened. It deletes the letter before it instead.
class RichInputFormatter extends TextInputFormatter {
  RichInputFormatter({required this.maxVisible});

  final int maxVisible;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue next,
  ) {
    var v = next;
    final o = old.text;
    final n = next.text;
    if (n.length < o.length) {
      final shortest = math.min(o.length, n.length);
      var p = 0;
      while (p < shortest && o.codeUnitAt(p) == n.codeUnitAt(p)) {
        p++;
      }
      var s = 0;
      while (s < shortest - p &&
          o.codeUnitAt(o.length - 1 - s) == n.codeUnitAt(n.length - 1 - s)) {
        s++;
      }
      final removed = o.substring(p, o.length - s);
      final inserted = n.substring(p, n.length - s);
      if (inserted.isEmpty &&
          removed.isNotEmpty &&
          removed.codeUnits.every(isRichMarker)) {
        var j = p - 1;
        while (j >= 0 && isRichMarker(o.codeUnitAt(j))) {
          j--;
        }
        if (j < 0) return old;
        v = TextEditingValue(
          text: o.substring(0, j) + o.substring(j + 1),
          selection: TextSelection.collapsed(offset: j),
        );
      }
    }
    if (richVisibleLength(v.text) > maxVisible ||
        v.text.length > kMaxSavedChars) {
      return old;
    }
    return v;
  }
}

// -- The font and size controls ----------------------------------------------

/// The font row and the size bar, shared by the post and story makers.
///
/// The bar works on the selected words when some are selected, and on the whole
/// text when none are.
class RichStyleBar extends StatelessWidget {
  const RichStyleBar({
    super.key,
    required this.font,
    required this.onFont,
    required this.level,
    required this.onLevel,
    required this.hasSelection,
  });

  final PostFont font;
  final ValueChanged<PostFont> onFont;

  /// The size the bar shows: the selected words', or the whole text's.
  final int level;
  final ValueChanged<int> onLevel;
  final bool hasSelection;

  static const _ink = Color(0xFF1F2A37);
  static const _muted = Color(0xFF6B7785);

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: PostFont.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = PostFont.values[i];
              final on = f == font;
              return Semantics(
                button: true,
                selected: on,
                label: '${f.label} font',
                child: GestureDetector(
                  onTap: () => onFont(f),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? primary : Colors.white,
                      borderRadius: BorderRadius.circular(40),
                      border: Border.all(
                        color: on ? primary : const Color(0xFFD5DDE3),
                      ),
                    ),
                    child: Text(
                      f.label,
                      style: TextStyle(
                        fontFamily: f.family,
                        fontWeight: f.weight ?? FontWeight.w700,
                        fontSize: 15,
                        color: on ? Colors.white : _ink,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Text(
              'A',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _muted,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 10,
                  ),
                ),
                child: Slider(
                  min: 0,
                  max: (kSizeLevels - 1).toDouble(),
                  divisions: kSizeLevels - 1,
                  value: level.clamp(0, kSizeLevels - 1).toDouble(),
                  onChanged: (v) => onLevel(v.round()),
                ),
              ),
            ),
            const Text(
              'A',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: _muted,
              ),
            ),
          ],
        ),
        Text(
          hasSelection
              ? 'Resizing the selected words'
              : 'Resizing the whole text. Select words to size just those.',
          style: const TextStyle(fontSize: 11.5, color: _muted),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Highlight: `*words*` in the text. The Highlight button toggles it.

final _highlightRe = RegExp(r'\*([^*\n]+)\*');

bool _isBlankUnit(int u) => u == 0x20 || u == 0x09 || u == 0x0A || u == 0xA0;

/// A character that counts as "a word" for the highlight toggle: not a space,
/// a size/bold marker or a star.
bool _isLetterUnit(int u) => !_isBlankUnit(u) && !isRichMarker(u) && u != 0x2A;

/// The text with its highlight stars taken out: every other character with
/// whether it is highlighted, and for each text offset how many of those
/// characters come before it.
class _HighlightCells {
  _HighlightCells(String text) {
    final star = List<bool>.filled(text.length, false);
    final hotAt = List<bool>.filled(text.length, false);
    for (final m in _highlightRe.allMatches(text)) {
      star[m.start] = true;
      star[m.end - 1] = true;
      for (var i = m.start + 1; i < m.end - 1; i++) {
        hotAt[i] = true;
      }
    }
    for (var i = 0; i < text.length; i++) {
      before.add(units.length);
      if (!star[i]) {
        units.add(text.codeUnitAt(i));
        hot.add(hotAt[i]);
      }
    }
    before.add(units.length);
  }

  final units = <int>[];
  final hot = <bool>[];
  final before = <int>[];
}

(int, int)? _selectedCells(TextEditingValue v, _HighlightCells c) {
  final s = v.selection;
  if (!s.isValid || s.isCollapsed) return null;
  final lo = math.min(s.baseOffset, s.extentOffset).clamp(0, v.text.length);
  final hi = math.max(s.baseOffset, s.extentOffset).clamp(0, v.text.length);
  final a = c.before[lo];
  final b = c.before[hi];
  return a < b ? (a, b) : null;
}

/// Whether every selected word is highlighted, or null when the selection has
/// no words in it (nothing selected, or only spaces).
bool? highlightAtSelection(TextEditingValue v) {
  final c = _HighlightCells(v.text);
  final r = _selectedCells(v, c);
  if (r == null) return null;
  var any = false;
  for (var i = r.$1; i < r.$2; i++) {
    if (!_isLetterUnit(c.units[i])) continue;
    any = true;
    if (!c.hot[i]) return false;
  }
  return any ? true : null;
}

/// Highlights the selected words, or takes the highlight off them when they
/// are all highlighted already. Only the selected words change: selecting part
/// of a highlighted phrase leaves the rest highlighted, and highlighting a
/// stretch that touches an existing highlight joins them, so the text never
/// gets stars inside stars. Returns null when no words are selected.
TextEditingValue? toggleHighlightInSelection(TextEditingValue v) {
  final on = highlightAtSelection(v);
  if (on == null) return null;
  final c = _HighlightCells(v.text);
  final r = _selectedCells(v, c)!;
  var a = r.$1;
  var b = r.$2;
  final turnOn = !on;
  final n = c.units.length;

  if (turnOn) {
    // Keep the spaces at the ends of the selection out of the highlight.
    while (a < b && _isBlankUnit(c.units[a])) {
      a++;
    }
    while (b > a && _isBlankUnit(c.units[b - 1])) {
      b--;
    }
    for (var i = a; i < b; i++) {
      c.hot[i] = c.units[i] != 0x0A && c.units[i] != 0x2A;
    }
  } else {
    for (var i = a; i < b; i++) {
      c.hot[i] = false;
    }
    // The pieces left either side should not start or end on a space.
    for (var j = a - 1; j >= 0 && c.hot[j] && _isBlankUnit(c.units[j]); j--) {
      c.hot[j] = false;
    }
    for (var j = b; j < n && c.hot[j] && _isBlankUnit(c.units[j]); j++) {
      c.hot[j] = false;
    }
  }

  final out = StringBuffer();
  final at = List<int>.filled(n, 0);
  var len = 0;
  var open = false;
  void put(String s) {
    out.write(s);
    len += s.length;
  }

  for (var i = 0; i < n; i++) {
    if (c.hot[i] != open) {
      put('*');
      open = c.hot[i];
    }
    at[i] = len;
    put(String.fromCharCode(c.units[i]));
  }
  if (open) put('*');

  return TextEditingValue(
    text: out.toString(),
    selection: TextSelection(baseOffset: at[a], extentOffset: at[b - 1] + 1),
  );
}

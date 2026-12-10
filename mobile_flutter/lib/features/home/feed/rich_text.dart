import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Rich text for posts and stories: a font for the whole card and a size for
/// the whole text or for single words.
///
/// Nothing new is stored on the server. A sized run of words is saved inside
/// the text itself, wrapped in two invisible private-use characters:
/// U+E000..U+E009 opens a run (the character says which of the 10 sizes) and
/// U+E00A closes it. They are never shown, never counted as text, and are
/// stripped before the word check on the server.

const kRichOpenBase = 0xE000;
const kRichClose = 0xE00A;

bool isRichMarker(int unit) => unit >= kRichOpenBase && unit <= kRichClose;
bool _isOpen(int unit) => unit >= kRichOpenBase && unit < kRichClose;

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

// -- Reading and writing the size runs ---------------------------------------

/// One character at a time, each with its size level (null = the base size).
/// Characters are UTF-16 code units, the same unit text selections use.
class _Cells {
  _Cells(this.units, this.levels);
  final List<int> units;
  final List<int?> levels;
  int get length => units.length;
}

_Cells _parse(String text) {
  final units = <int>[];
  final levels = <int?>[];
  int? cur;
  for (final u in text.codeUnits) {
    if (_isOpen(u)) {
      cur = u - kRichOpenBase;
    } else if (u == kRichClose) {
      cur = null;
    } else {
      units.add(u);
      levels.add(cur);
    }
  }
  return _Cells(units, levels);
}

/// The text written back out, with [offsets]: where each character landed
/// (and, last, the end), so a selection can follow its characters.
({String text, List<int> offsets}) _write(_Cells c) {
  final b = StringBuffer();
  final offsets = <int>[];
  var len = 0;
  int? cur;
  void put(int u) {
    b.writeCharCode(u);
    len++;
  }

  for (var i = 0; i < c.length; i++) {
    if (c.levels[i] != cur) {
      if (cur != null) put(kRichClose);
      if (c.levels[i] != null) put(kRichOpenBase + c.levels[i]!);
      cur = c.levels[i];
    }
    offsets.add(len);
    put(c.units[i]);
  }
  offsets.add(len);
  if (cur != null) put(kRichClose);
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

/// Makes every word the same size again: drops all the runs.
TextEditingValue applyUniformSize(TextEditingValue v) {
  final plain = stripRichMarkers(v.text);
  final s = v.selection;
  return TextEditingValue(
    text: plain,
    selection: s.isValid
        ? TextSelection(
            baseOffset: _plainCount(v.text, s.baseOffset),
            extentOffset: _plainCount(v.text, s.extentOffset),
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

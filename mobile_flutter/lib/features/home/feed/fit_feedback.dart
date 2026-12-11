import 'dart:math' as math;

/// Nudges the size of the words in the composer's preview card after layout.
///
/// The size is first worked out from an estimate. Phones lay text out a touch
/// differently from the estimate, so the real height of the text box is
/// compared with the room the card gives it: if the words still run over, the
/// size goes down a little; if there is plenty of room, it goes back up.
///
/// A step of a few percent can change how many lines the words wrap to, so the
/// "plenty of room" reading at the smaller size can be followed by an overflow
/// at the bigger one. Without a memory of that, the size went down, up, down,
/// up on every frame at the largest text size and the card flickered. So the
/// size that overflowed is remembered, and the size never goes back up to it
/// until something that changes the layout does.
class FitFeedback {
  /// How much the words are scaled (1 = the estimate as it is).
  double correction = 1.0;

  /// A step down (and the same step back up).
  static const double step = 0.94;

  /// The words need to use less than this share of the room before the size
  /// is allowed to grow.
  static const double _roomyShare = 0.8;

  /// The smallest [correction] seen to overflow; the size stays below it.
  double _overflowAt = double.infinity;
  Object? _settings;
  int _length = 0;

  /// Call before each check with what the layout depends on besides the text:
  /// size, font, alignment, width, and so on ([settings] is compared with
  /// `==`, so a record works), and how long the text is.
  ///
  /// What was learnt is forgotten when the settings change, or when the text
  /// gets shorter (it may fit a bigger size now). Longer text never needs a
  /// bigger size than the shorter text did, so what was learnt still holds.
  void observe({required Object settings, required int textLength}) {
    if (settings != _settings || textLength < _length) {
      _overflowAt = double.infinity;
    }
    _settings = settings;
    _length = textLength;
  }

  /// Compares the words' real height [actual] with the [room] and adjusts
  /// [correction]. Returns true when it changed (the card needs to be laid out
  /// again). [atMinimum] is true when the words are already as small as they
  /// are allowed to get.
  bool update({
    required double actual,
    required double room,
    required bool atMinimum,
  }) {
    if (actual > room + 1 && !atMinimum) {
      _overflowAt = math.min(_overflowAt, correction);
      correction *= step;
      return true;
    }
    if (correction < 1 && actual <= room * _roomyShare) {
      final bigger = math.min(1.0, correction / step);
      // Not back up to a size that is known to overflow.
      if (bigger < _overflowAt - 1e-9) {
        correction = bigger;
        return true;
      }
    }
    return false;
  }
}

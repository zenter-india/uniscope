import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/fit_feedback.dart';

// A stand-in for the real layout: above [wrapAt] the words wrap to three lines
// and overflow the room; at or below it they wrap to two and leave plenty of
// room. That jump is what made the size go down, up, down, up.
double _layout(double correction, {double wrapAt = 0.9, double room = 100}) =>
    correction > wrapAt ? room * 1.2 : room * 0.7;

/// Runs the feedback the way the composer does: after each layout, compare,
/// adjust, lay out again. Returns how many adjustments it took to stop.
int _settle(
  FitFeedback f, {
  double wrapAt = 0.9,
  bool Function()? atMinimum,
  int limit = 50,
}) {
  var changes = 0;
  for (var i = 0; i < limit; i++) {
    final changed = f.update(
      actual: _layout(f.correction, wrapAt: wrapAt),
      room: 100,
      atMinimum: atMinimum?.call() ?? false,
    );
    if (!changed) return changes;
    changes++;
  }
  return limit;
}

void main() {
  test('stops when a step up would bring the overflow back', () {
    final f = FitFeedback()..observe(settings: 'a', textLength: 10);
    final changes = _settle(f);
    expect(changes, lessThan(5));
    // It ends at a size that fits.
    expect(_layout(f.correction), lessThan(100));
  });

  test('settles however the wrap falls', () {
    for (final wrapAt in [0.3, 0.5, 0.8, 0.9, 0.94, 0.97]) {
      final f = FitFeedback()..observe(settings: 'a', textLength: 10);
      expect(_settle(f, wrapAt: wrapAt), lessThan(50), reason: '$wrapAt');
    }
  });

  test('goes back up when the text gets shorter', () {
    final f = FitFeedback()..observe(settings: 'a', textLength: 40);
    _settle(f);
    final small = f.correction;
    expect(small, lessThan(1));

    // Shorter text: the old overflow no longer applies and there is room.
    f.observe(settings: 'a', textLength: 20);
    final grew = f.update(actual: 40, room: 100, atMinimum: false);
    expect(grew, isTrue);
    expect(f.correction, greaterThan(small));
  });

  test('goes back up when a setting changes', () {
    final f = FitFeedback()..observe(settings: 'big', textLength: 40);
    _settle(f);
    final small = f.correction;

    f.observe(settings: 'smaller', textLength: 40);
    final grew = f.update(actual: 40, room: 100, atMinimum: false);
    expect(grew, isTrue);
    expect(f.correction, greaterThan(small));
  });

  test('longer text keeps what was learnt', () {
    final f = FitFeedback()..observe(settings: 'a', textLength: 10);
    _settle(f);
    final settled = f.correction;

    f.observe(settings: 'a', textLength: 11);
    expect(f.update(actual: 70, room: 100, atMinimum: false), isFalse);
    expect(f.correction, settled);
  });

  test('does not shrink below the minimum size', () {
    final f = FitFeedback()..observe(settings: 'a', textLength: 10);
    expect(f.update(actual: 500, room: 100, atMinimum: true), isFalse);
    expect(f.correction, 1.0);
  });

  test('never grows past the estimate', () {
    final f = FitFeedback()..observe(settings: 'a', textLength: 10);
    f.update(actual: 500, room: 100, atMinimum: false);
    f.observe(settings: 'b', textLength: 10);
    for (var i = 0; i < 5; i++) {
      f.update(actual: 10, room: 100, atMinimum: false);
    }
    expect(f.correction, lessThanOrEqualTo(1.0));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/blocked_words.dart';

/// Mirrors backend/src/modules/community/moderation/blocked-words.spec.ts so
/// the app's early warning and the server's check agree.
void main() {
  final m = BlockedWordsMatcher(const [
    'fuck',
    'shit',
    'bullshit',
    'bitch',
    'ass',
    'cock',
    'gand',
    'randi',
    'chutiya',
    'madarchod',
    'चूतिया',
    'dalla',
  ]);

  test('passes clean text', () {
    expect(m.find('Visit the hostel before you decide.'), isEmpty);
  });

  test('does not read the *highlight* stars as masked letters', () {
    // "*all*" used to match dalla (the two stars standing in for d and a).
    for (final ok in [
      'we *all* want this',
      '*all*',
      '*also I have left some space so that we*',
    ]) {
      expect(m.find(ok), isEmpty, reason: ok);
    }
    expect(m.find('what the f*ck'), ['f*ck']);
    expect(m.find('you are a *bitch* today'), ['bitch']);
  });

  test('leaves harmless words alone', () {
    for (final ok in [
      'This class is great',
      'Assess the college first',
      'I passed my exams',
      'Hitchcock movies',
      'Grand campus',
      'My cocktail',
      'as soon as possible',
      'chod do yaar, next round try karo',
      'The rand is a currency',
    ]) {
      expect(m.find(ok), isEmpty, reason: ok);
    }
  });

  test('catches plain words', () {
    expect(m.find('what the fuck'), ['fuck']);
    expect(m.find('tu chutiya hai'), ['chutiya']);
    expect(m.find('Madarchod'), ['Madarchod']);
  });

  test('sees through tricks', () {
    expect(m.find('f*ck this'), ['f*ck']);
    expect(m.find('fuuuuuck'), ['fuuuuuck']);
    expect(m.find('chut1ya'), ['chut1ya']);
    expect(m.find(r'$hit'), [r'$hit']);
    expect(m.find('f u c k'), ['f u c k']);
    expect(m.find('s.h.i.t'), ['s.h.i.t']);
    expect(m.find('BITCHES everywhere'), ['BITCHES']);
    expect(m.find('this is *bullshit*'), ['bullshit']);
  });

  test('catches Devanagari', () {
    expect(m.find('तू चूतिया है'), ['चूतिया']);
  });

  test('an empty list never matches', () {
    expect(BlockedWordsMatcher(const []).find('anything'), isEmpty);
  });
}

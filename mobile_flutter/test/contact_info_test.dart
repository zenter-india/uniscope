import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/contact_info.dart';

/// Mirrors backend/src/modules/community/moderation/contact-info.spec.ts so
/// the app's early warning and the server's check agree.
void main() {
  test('passes ordinary posts and comments', () {
    for (final ok in [
      'Visit the hostel before you decide.',
      'I scored 650 in NEET and got a government seat.',
      'The fee is 1,20,000 a year, hostel extra.',
      'Batches of 2023 2024 2025 all had the same cutoff.',
      'We were 120 students in 2 sections, around 60 each.',
      'Call it at 9 pm, then meet me at college.',
      'Ph.D after B.Tech is common. e.g. IIT students.',
      'Doing B.Com and M.Com, then CA. Also B.Sc Nursing.',
      'Joined AIIMS.In the first year it was tough.',
      'Cutoff was 99.5 percentile in round 1, 98.7 in round 2.',
      'Mess food is fine @ 3pm, hostel is far.',
      'Anyone someone else knows? one two three, that is all.',
      'Whats up everyone, how is the campus?',
    ]) {
      expect(findContactInfo(ok), isEmpty, reason: ok);
    }
  });

  test('catches phone numbers however they are written', () {
    expect(findContactInfo('call 9876543210 now'), ['9876543210']);
    expect(findContactInfo('+91 98765 43210'), ['+91 98765 43210']);
    expect(findContactInfo('098765-43210'), ['098765-43210']);
    expect(findContactInfo('9 8 7 6 5 4 3 2 1 0'), ['9 8 7 6 5 4 3 2 1 0']);
    expect(findContactInfo('*98765* *43210*'), ['98765 43210']);
    expect(findContactInfo('९८७६५४३२१०'), ['9876543210']);
  });

  test('catches spelled-out numbers', () {
    expect(findContactInfo('nine eight seven six five four three two one zero'), hasLength(1));
    expect(findContactInfo('98765 four three two one'), hasLength(1));
  });

  test('catches links', () {
    expect(findContactInfo('see https://example.com/join?x=1'), ['https://example.com/join?x=1']);
    expect(findContactInfo('www.mysite.in'), ['www.mysite.in']);
    expect(findContactInfo('join t.me/uniscopegroup'), ['t.me/uniscopegroup']);
    expect(findContactInfo('bit.ly/abc123'), ['bit.ly/abc123']);
    expect(findContactInfo('mysite.com'), ['mysite.com']);
    expect(findContactInfo('mysite dot com'), ['mysite dot com']);
    expect(findContactInfo('mysite (dot) in'), ['mysite (dot) in']);
  });

  test('catches emails, UPI ids and handles', () {
    expect(findContactInfo('mail me at rahul.k@gmail.com'), ['rahul.k@gmail.com']);
    expect(findContactInfo('pay rahul@okaxis'), ['rahul@okaxis']);
    expect(findContactInfo('9876543210@ybl'), ['9876543210@ybl']);
    expect(findContactInfo('rahul (at) gmail dot com'), hasLength(1));
    expect(findContactInfo('rahul at gmail dot com'), hasLength(1));
    expect(findContactInfo('follow @rahul_k for more'), ['@rahul_k']);
  });

  test('catches WhatsApp, Telegram, Snapchat and Discord', () {
    expect(findContactInfo('ping me on WhatsApp'), ['WhatsApp']);
    expect(findContactInfo('w h a t s a p p me'), ['w h a t s a p p']);
    expect(findContactInfo('join our Telegram group'), ['Telegram']);
    expect(findContactInfo('add me on snapchat'), ['snapchat']);
    expect(findContactInfo('discord server link'), ['discord']);
  });

  test('returns each thing once, without its pieces', () {
    expect(findContactInfo('me@gmail.com me@gmail.com'), ['me@gmail.com']);
  });
}

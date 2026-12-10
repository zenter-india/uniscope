import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

ScopePoll _poll({String? myVote, bool closed = false, DateTime? endsAt}) =>
    ScopePoll(
      options: const [
        PollOption(id: 'a', text: 'Faculty', votes: 3),
        PollOption(id: 'b', text: 'Hostel', votes: 1),
        PollOption(id: 'c', text: 'Placements', votes: 0),
      ],
      totalVotes: 4,
      myVote: myVote,
      endsAt: endsAt ?? DateTime.now().add(const Duration(days: 2, hours: 3)),
      closed: closed,
    );

void main() {
  test('reads a poll from the API response', () {
    final p = ScopePoll.fromJson({
      'options': [
        {'id': 'a', 'text': 'Yes', 'votes': 2},
        {'id': 'b', 'text': 'No', 'votes': 1},
      ],
      'totalVotes': 3,
      'myVote': 'b',
      'endsAt': '2030-01-01T00:00:00.000Z',
      'closed': false,
    });
    expect(p.options.map((o) => o.text), ['Yes', 'No']);
    expect(p.totalVotes, 3);
    expect(p.voted, isTrue);
    expect(p.myVote, 'b');
  });

  test('a post without a poll has none', () {
    final post = ScopePost.fromJson({
      'id': '1',
      'type': 'INSIGHT',
      'text': 'hi',
      'createdAt': '2030-01-01T00:00:00.000Z',
      'author': {
        'id': 'u',
        'displayName': 'A',
        'role': 'ASPIRANT',
        'detail': '',
      },
      'poll': null,
    });
    expect(post.poll, isNull);
    expect(postTypeFromWire('POLL'), PostType.poll);
  });

  test('a first vote adds one to the option and the total', () {
    final v = _poll().withVote('c');
    expect(v.myVote, 'c');
    expect(v.totalVotes, 5);
    expect(v.options.map((o) => o.votes), [3, 1, 1]);
  });

  test('changing a vote moves it and keeps the total', () {
    final v = _poll(myVote: 'a').withVote('b');
    expect(v.myVote, 'b');
    expect(v.totalVotes, 4);
    expect(v.options.map((o) => o.votes), [2, 2, 0]);
  });

  test('voting for the same option changes nothing', () {
    final p = _poll(myVote: 'a');
    expect(identical(p.withVote('a'), p), isTrue);
  });

  test('says how long is left', () {
    expect(_poll().timeLeft, '2d left');
    expect(
      _poll(
        endsAt: DateTime.now().add(const Duration(days: 3, seconds: -5)),
      ).timeLeft,
      '3d left',
    );
    expect(
      _poll(
        endsAt: DateTime.now().add(const Duration(hours: 30, minutes: 1)),
      ).timeLeft,
      '30h left',
    );
    expect(
      _poll(
        endsAt: DateTime.now().add(const Duration(hours: 5, minutes: 1)),
      ).timeLeft,
      '5h left',
    );
    expect(
      _poll(
        endsAt: DateTime.now().add(const Duration(minutes: 20, seconds: 5)),
      ).timeLeft,
      '20m left',
    );
    expect(
      _poll(
        closed: true,
        endsAt: DateTime.now().subtract(const Duration(hours: 1)),
      ).timeLeft,
      'Ended',
    );
  });
}

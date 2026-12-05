import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

ScopePost _post(Map<String, dynamic> counts, {String? mine}) => ScopePost.fromJson({
      'id': '1',
      'type': 'INSIGHT',
      'text': 'hi',
      'createdAt': '2030-01-01T00:00:00.000Z',
      'author': {'id': 'u', 'displayName': 'A', 'role': 'ASPIRANT', 'detail': ''},
      'counts': counts,
      'myReaction': mine,
    });

void main() {
  test('the picker offers Spark first, then four more', () {
    expect(kPickerReactions.map((r) => r.label), [
      'Spark',
      'Insightful',
      'Support',
      'Celebrate',
      'Same here',
    ]);
    expect(kPickerReactions.first, Reaction.helpful);
  });

  test('every reaction maps to and from the server value', () {
    for (final r in Reaction.values) {
      expect(reactionFromWire(r.wire), r);
    }
    expect(Reaction.helpful.wire, 'HELPFUL');
    expect(Reaction.celebrate.wire, 'CELEBRATE');
    expect(reactionFromWire('NOPE'), isNull);
  });

  test('reads the new counts and the viewer\'s own reaction', () {
    final p = _post({'HELPFUL': 4, 'INSIGHTFUL': 2, 'SUPPORT': 1}, mine: 'INSIGHTFUL');
    expect(p.count(Reaction.insightful), 2);
    expect(p.totalReactions, 7);
    expect(p.myReaction, Reaction.insightful);
  });

  test('the top kinds are listed most used first, at most three', () {
    final p = _post({'HELPFUL': 1, 'INSIGHTFUL': 5, 'SUPPORT': 3, 'CELEBRATE': 2});
    expect(p.topReactions(), [Reaction.insightful, Reaction.support, Reaction.celebrate]);
    expect(p.topReactions(1), [Reaction.insightful]);
  });

  test('an older Inspiring counts as Spark', () {
    final p = _post({'HELPFUL': 2, 'INSPIRING': 3, 'SUPPORT': 4});
    expect(p.totalReactions, 9);
    expect(p.topReactions(), [Reaction.helpful, Reaction.support]);
    expect(Reaction.inspiring.shown, Reaction.helpful);
    expect(Reaction.inspiring.label, 'Spark');
  });

  test('no reactions means nothing to show', () {
    final p = _post({});
    expect(p.totalReactions, 0);
    expect(p.topReactions(), isEmpty);
  });
}

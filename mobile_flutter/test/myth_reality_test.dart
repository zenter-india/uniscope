import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/myth_reality.dart';

class _MemoryStore implements MythStore {
  _MemoryStore([Map<int, bool>? start]) : saved = {...?start};
  Map<int, bool> saved;

  @override
  Future<Map<int, bool>> load() async => {...saved};

  @override
  Future<void> save(Map<int, bool> answers) async => saved = {...answers};
}

void main() {
  group('statements', () {
    test('every day picks one, the same all day, and they rotate', () {
      expect(mythForDay(10).text, mythForDay(10).text);
      expect(mythForDay(10).text, isNot(mythForDay(11).text));
      expect(mythForDay(0).text, mythForDay(kMythStatements.length).text);
    });

    test('all statements are different and have a reason', () {
      final texts = kMythStatements.map((s) => s.text).toSet();
      expect(texts.length, kMythStatements.length);
      expect(kMythStatements.every((s) => s.why.length > 20), isTrue);
    });

    test('the day changes at midnight in India', () {
      // 2026-12-08 18:29 UTC is 23:59 in India; one minute later it is the next day.
      final before = mythDayNumber(DateTime.utc(2026, 12, 8, 18, 29));
      final after = mythDayNumber(DateTime.utc(2026, 12, 8, 18, 31));
      expect(after, before + 1);
    });
  });

  group('streak', () {
    test('counts days in a row, ending today or yesterday', () {
      expect(mythStreak({}, 10), 0);
      expect(mythStreak({10: true}, 10), 1);
      expect(mythStreak({8: true, 9: false, 10: true}, 10), 3);
      // Today not played yet: yesterday's run still counts.
      expect(mythStreak({8: true, 9: false}, 10), 2);
      // A missed day breaks it.
      expect(mythStreak({7: true, 9: true, 10: true}, 10), 2);
      expect(mythStreak({7: true}, 10), 0);
    });
  });

  group('the card', () {
    Widget app(_MemoryStore store, {int day = 100}) => ProviderScope(
      overrides: [mythStoreProvider.overrideWithValue(store)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: MythRealityCard(day: day)),
        ),
      ),
    );

    testWidgets('shows the statement and two buttons', (tester) async {
      final store = _MemoryStore();
      await tester.pumpWidget(app(store));
      await tester.pumpAndSettle();
      expect(find.textContaining(mythForDay(100).text), findsOneWidget);
      expect(find.text('Myth'), findsOneWidget);
      expect(find.text('Reality'), findsOneWidget);
    });

    testWidgets('a guess reveals the answer and is kept', (tester) async {
      final store = _MemoryStore();
      await tester.pumpWidget(app(store));
      await tester.pumpAndSettle();
      final s = mythForDay(100);
      await tester.tap(find.text(s.isMyth ? 'Myth' : 'Reality'));
      await tester.pumpAndSettle();
      expect(find.textContaining('You got it!'), findsOneWidget);
      expect(find.text(s.why), findsOneWidget);
      expect(find.text('Myth'), findsNothing);
      expect(store.saved[100], s.isMyth);
    });

    testWidgets('a wrong guess says so, and the streak shows', (tester) async {
      final s = mythForDay(100);
      final store = _MemoryStore({99: true});
      await tester.pumpWidget(app(store));
      await tester.pumpAndSettle();
      expect(find.text('1 day'), findsOneWidget);
      await tester.tap(find.text(s.isMyth ? 'Reality' : 'Myth'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not quite'), findsOneWidget);
      expect(find.text('2 days'), findsOneWidget);
    });

    testWidgets('a returning player sees the answer straight away', (
      tester,
    ) async {
      final s = mythForDay(100);
      await tester.pumpWidget(app(_MemoryStore({100: s.isMyth})));
      await tester.pumpAndSettle();
      expect(find.text(s.why), findsOneWidget);
      expect(find.text('Challenge a friend'), findsOneWidget);
    });
  });
}

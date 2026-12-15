import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/community_api.dart';
import 'package:uniscope_mobile/features/home/feed/rich_text.dart';
import 'package:uniscope_mobile/features/home/feed/scope_composer.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';

/// What the composer sent to the server on the last Post / Save.
({String text, bool bold})? _sent;

ScopePost _post(String text, {bool bold = true}) => ScopePost(
  id: 'p1',
  type: PostType.insight,
  text: text,
  createdAt: DateTime(2026, 12, 8),
  author: const CommunityAuthor(
    id: 'a1',
    displayName: 'Anu',
    role: 'MENTOR',
    detail: '',
  ),
  bold: bold,
);

class _FakeApi extends CommunityApi {
  _FakeApi() : super(Dio());

  @override
  Future<List<String>> blockedWords() async => const [];

  @override
  Future<ScopePost> create({
    required PostType type,
    required String text,
    required int theme,
    required TextAlign align,
    required int size,
    required bool bold,
    List<String>? options,
    int? pollDays,
  }) async {
    _sent = (text: text, bold: bold);
    return _post(text, bold: bold);
  }

  @override
  Future<ScopePost> update(
    String id, {
    required PostType type,
    required String text,
    required int theme,
    required TextAlign align,
    required int size,
    required bool bold,
    List<String>? options,
  }) async {
    _sent = (text: text, bold: bold);
    return _post(text, bold: bold);
  }
}

Future<void> _open(WidgetTester tester, {ScopePost? editing}) async {
  tester.view.physicalSize = const Size(411, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  _sent = null;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [communityApiProvider.overrideWithValue(_FakeApi())],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    showScopeComposer(context, author: 'Anu', editing: editing),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

TextEditingController _field(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).first).controller!;

Future<void> _select(WidgetTester tester, int a, int b) async {
  _field(tester).selection = TextSelection(baseOffset: a, extentOffset: b);
  await tester.pump();
}

final _bold = find.byIcon(Icons.format_bold_rounded);

Future<void> _tapBold(WidgetTester tester) async {
  await tester.ensureVisible(_bold);
  await tester.pump();
  await tester.tap(_bold);
  await tester.pumpAndSettle();
}

/// The B button is lit when its icon is drawn white (on teal).
bool _boldLit(WidgetTester tester) =>
    tester.widget<Icon>(_bold).color == Colors.white;

/// The weight each part of the typed text is drawn at in the editor.
List<(String, FontWeight?)> _drawnWeights(WidgetTester tester) {
  final editable = tester.widget<EditableText>(find.byType(EditableText).first);
  final span = editable.controller.buildTextSpan(
    context: tester.element(find.byType(EditableText).first),
    style: editable.style,
    withComposing: false,
  );
  return [
    for (final c in span.children!.whereType<TextSpan>())
      if (c.style?.fontSize != 0.01 && (c.text ?? '').isNotEmpty)
        (c.text!, c.style?.fontWeight),
  ];
}

String _m(int unit) => String.fromCharCode(unit);

void main() {
  testWidgets('B bolds only the selected words, and again turns them plain', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'hello big world');
    await tester.pump();
    expect(_boldLit(tester), isFalse, reason: 'a new post starts plain');

    await _select(tester, 6, 9);
    await _tapBold(tester);
    expect(
      _field(tester).text,
      'hello ${_m(0xE01A)}big${_m(kRichClose)} world',
    );
    expect(_boldLit(tester), isTrue);

    await _tapBold(tester);
    expect(_field(tester).text, 'hello big world');
    expect(_boldLit(tester), isFalse);
  });

  testWidgets('B with nothing selected says what to do and changes nothing', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'hello big world');
    await tester.pump();
    await _tapBold(tester);
    expect(
      find.text('Select the words you want to make bold first.'),
      findsOneWidget,
    );
    expect(_field(tester).text, 'hello big world');
    // Let the message go away, so no timer outlives the test.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('bold shows in the editor in a font with one weight (Modern)', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'hello big world');
    await tester.ensureVisible(find.text('Modern'));
    await tester.tap(find.text('Modern'));
    await tester.pumpAndSettle();
    await _select(tester, 6, 9);
    await _tapBold(tester);

    final weights = _drawnWeights(tester);
    expect(weights.firstWhere((w) => w.$1 == 'big').$2, FontWeight.w700);
    expect(
      weights.firstWhere((w) => w.$1.contains('hello')).$2,
      FontWeight.w300,
    );
    expect(
      weights.firstWhere((w) => w.$1.contains('world')).$2,
      FontWeight.w300,
    );
  });

  testWidgets(
    'a new post is saved with bold words in the text, not as a whole',
    (tester) async {
      await _open(tester);
      await tester.enterText(find.byType(TextField).first, 'hello big world');
      await _select(tester, 6, 9);
      await _tapBold(tester);
      // Post is at the foot of the controls, under the (taller) card.
      await tester.ensureVisible(find.text('Post'));
      await tester.pump();
      await tester.tap(find.text('Post'));
      await tester.pumpAndSettle();
      expect(_sent!.text, 'hello ${_m(0xE01A)}big${_m(kRichClose)} world');
      expect(_sent!.bold, isFalse);
    },
  );

  testWidgets('an older all-bold post: untouched it is saved the same way', (
    tester,
  ) async {
    await _open(tester, editing: _post('hello big world'));
    expect(_boldLit(tester), isTrue, reason: 'the whole post was bold');
    await tester.enterText(find.byType(TextField).first, 'hello big world!');
    await tester.pump();
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(_sent!.text, 'hello big world!');
    expect(_sent!.bold, isTrue);
  });

  testWidgets(
    'an older all-bold post: B then makes just the selected words plain',
    (tester) async {
      await _open(tester, editing: _post('hello big world'));
      await _select(tester, 6, 9);
      await _tapBold(tester);

      final weights = _drawnWeights(tester);
      final hello = weights.firstWhere((w) => w.$1.contains('hello')).$2;
      final big = weights.firstWhere((w) => w.$1 == 'big').$2;
      expect(big, isNot(hello));
      expect(hello, FontWeight.w800, reason: 'the rest stays bold');
      expect(big, FontWeight.w600, reason: 'only the selected word is plain');

      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(stripRichMarkers(_sent!.text), 'hello big world');
      expect(_sent!.bold, isFalse, reason: 'the whole-post switch is retired');
    },
  );
}

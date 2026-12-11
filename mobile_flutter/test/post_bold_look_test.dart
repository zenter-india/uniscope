import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/rich_text.dart';

/// Bold has to be visible in every card font, not just Classic (the font files
/// of the other four each have a single weight, so the engine has to thicken
/// the letters itself). This draws real text with the real font files and
/// counts the ink.
Future<void> _load(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File(f).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<int> _ink(WidgetTester tester, TextStyle style) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(8),
            child: Text(
              'Hamburgefonstiv 123',
              style: style.copyWith(color: Colors.black, fontSize: 40),
            ),
          ),
        ),
      ),
    ),
  );
  final dark = await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    var n = 0;
    for (var i = 0; i < data.lengthInBytes; i += 4) {
      if (data.getUint8(i) < 128) n++;
    }
    return n;
  });
  return dark!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _load('Manrope', [
      'assets/fonts/Manrope-SemiBold.ttf',
      'assets/fonts/Manrope-ExtraBold.ttf',
    ]);
    await _load('PostModern', ['assets/fonts/post/Lato-Light.ttf']);
    await _load('PostNeon', ['assets/fonts/post/Pacifico-Regular.ttf']);
    await _load('PostTypewriter', ['assets/fonts/post/CourierPrime-Bold.ttf']);
    await _load('PostStrong', ['assets/fonts/post/Anton-Regular.ttf']);
  });

  for (final font in PostFont.values) {
    testWidgets('bold words are visibly heavier in ${font.label}', (
      tester,
    ) async {
      // What the card draws: Classic at its normal weight, the others at the
      // one weight their file has; bold at the next step up.
      final plainWeight = font.weight ?? FontWeight.w600;
      final family = font.family ?? 'Manrope';
      final plain = await _ink(
        tester,
        TextStyle(fontFamily: family, fontWeight: plainWeight),
      );
      final bold = await _ink(
        tester,
        TextStyle(fontFamily: family, fontWeight: boldWeightOf(plainWeight)),
      );
      // ignore: avoid_print
      print(
        '${font.label}: plain $plain px, bold $bold px '
        '(+${((bold / plain - 1) * 100).toStringAsFixed(1)}%)',
      );
      expect(
        bold,
        greaterThan((plain * 1.04).round()),
        reason: '${font.label} bold must put down clearly more ink',
      );
    });
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/wallet_api.dart';
import 'package:uniscope_mobile/features/wallet/wallet_screen.dart';
import 'package:uniscope_mobile/widgets/app_widgets.dart';

/// The tests draw in a stand-in font with wide letters unless the app's own is
/// loaded; a height check needs the real one.
Future<void> _loadAppFont(WidgetTester t) => t.runAsync(() async {
  final loader = FontLoader('Manrope');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('assets/fonts/Manrope-$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
});

void main() {
  testWidgets('the two monthly boxes are the same height', (t) async {
    await _loadAppFont(t);
    t.view.physicalSize = const Size(720, 1600);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Manrope'),
        home: const Scaffold(
          // A Column, as on the real screen, so the row is not forced to fill
          // the whole body and each box keeps the height its own text needs.
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [MonthlyStatsRow(entries: <LedgerEntry>[])],
            ),
          ),
        ),
      ),
    );

    final cards = find.byType(AppCard);
    expect(cards, findsNWidgets(2));
    final a = t.getSize(cards.at(0)).height;
    final b = t.getSize(cards.at(1)).height;
    expect(a, b, reason: 'monthly boxes differ: $a vs $b');
    expect(t.takeException(), isNull);
  });
}

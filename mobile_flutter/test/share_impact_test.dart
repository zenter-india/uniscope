import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/mentors_api.dart';
import 'package:uniscope_mobile/core/network/users_api.dart';
import 'package:uniscope_mobile/core/theme/app_theme.dart';
import 'package:uniscope_mobile/features/home/mentor_home_screen.dart';
import 'package:uniscope_mobile/features/sharing/impact/impact_card.dart';
import 'package:uniscope_mobile/features/sharing/impact/share_impact_screen.dart';
import 'package:uniscope_mobile/features/sharing/share_image.dart'
    show ShareImageFn;
import 'package:uniscope_mobile/state/auth_controller.dart';

MentorDashboardStats _stats({double? rating = 4.8}) => MentorDashboardStats(
  todaysSessionsCount: 0,
  minutesConsultedToday: 0,
  todaysEarningsMinor: 0,
  weeklyEarningsMinor: 0,
  monthlyEarningsMinor: 0,
  totalSessionsCount: 40,
  totalMinutesConsulted: 480,
  totalEarningsMinor: 1250000, // ₹12,500
  studentsHelpedCount: 28,
  chatsCount: 256,
  rating: rating,
  reviewCount: 3,
  recentSessions: const [],
);

const _data = ImpactCardData(
  stats: [
    ImpactStat('Earned', '₹12,500'),
    ImpactStat('Lives impacted', '28'),
    ImpactStat('Minutes mentored', '480'),
    ImpactStat('Chats', '256'),
  ],
  referralCode: 'UNS123',
);

// A 1×1 PNG, standing in for a photo the mentor picked.
final Uint8List _photo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Widget _screen({
  ShareImageFn? share,
  SaveImageFn? save,
  MentorDashboardStats? stats,
}) {
  return ProviderScope(
    overrides: [
      mentorDashboardStatsProvider.overrideWith(
        (ref) async => stats ?? _stats(),
      ),
      myProfileProvider.overrideWith(
        (ref) async => const UserProfile(
          id: 'm1',
          role: UserRole.mentor,
          displayName: 'Gentle Wolf',
          verificationStatus: 'VERIFIED',
          isActive: true,
          createdAt: '',
          uniqueId: 'UNS123',
        ),
      ),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      home: ShareImpactScreen(
        share: share,
        save: save,
        pickPhoto: () async => _photo,
      ),
    ),
  );
}

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

ImpactCard _card(WidgetTester tester) =>
    tester.widget<ImpactCard>(find.byType(ImpactCard));

void main() {
  // The real app font, so layout in these tests matches a phone.
  setUpAll(() async {
    final loader = FontLoader('Manrope');
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(rootBundle.load('assets/fonts/Manrope-$f.ttf'));
    }
    await loader.load();
  });

  group('formatRupeesIndian', () {
    test('groups the way Indian amounts are written', () {
      expect(formatRupeesIndian(0), '₹0');
      expect(formatRupeesIndian(999), '₹999');
      expect(formatRupeesIndian(12500), '₹12,500');
      expect(formatRupeesIndian(125000), '₹1,25,000');
      expect(formatRupeesIndian(12345678), '₹1,23,45,678');
    });
  });

  group('buildImpactCardData', () {
    test('uses the lifetime numbers, with earnings in rupees', () {
      final d = buildImpactCardData(
        _stats(),
        referralCode: 'UNS123',
        showEarnings: true,
      );
      expect(d.stats.map((s) => '${s.label}=${s.value}'), [
        'Earned=₹12,500',
        'Lives impacted=28',
        'Minutes mentored=480',
        'Chats=256',
      ]);
      expect(d.referralCode, 'UNS123');
    });

    test('with earnings hidden the money cell shows the rating instead', () {
      final d = buildImpactCardData(
        _stats(),
        referralCode: 'X',
        showEarnings: false,
      );
      expect(d.stats.first.label, 'Rating');
      expect(d.stats.first.value, '4.8 ★');
      expect(d.stats.map((s) => s.value).join(), isNot(contains('₹')));
    });

    test('with earnings hidden and no rating yet it shows sessions', () {
      final d = buildImpactCardData(
        _stats(rating: null),
        referralCode: 'X',
        showEarnings: false,
      );
      expect(d.stats.first.label, 'Sessions');
      expect(d.stats.first.value, '40');
    });
  });

  group('ImpactCard', () {
    for (final style in ImpactStyle.values) {
      testWidgets('${style.label} shows every number and the referral block', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 270,
                  child: ImpactCard(data: _data, style: style),
                ),
              ),
            ),
          ),
        );
        // The see-through card is just the numbers and the code (no headline,
        // no "Refer now" lines), so it can sit over any photo.
        final full = style != ImpactStyle.transparent;
        for (final t in [
          if (full) ...['Your experience.', 'Someone’s Future.'],
          'Earned',
          '₹12,500',
          'Lives impacted',
          '28',
          'Minutes mentored',
          '480',
          'Chats',
          '256',
          if (full) ...['Refer now &', 'Unlock exclusive rewards'],
          'My referral code',
          'UNS123',
        ]) {
          expect(find.text(t), findsOneWidget, reason: '${style.label}: $t');
        }
      });
    }

    testWidgets('a long referral code shrinks instead of overflowing', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 270,
                child: ImpactCard(
                  data: const ImpactCardData(
                    stats: [
                      ImpactStat('Earned', '₹1,23,45,678'),
                      ImpactStat('Lives impacted', '28'),
                      ImpactStat('Minutes mentored', '480'),
                      ImpactStat('Chats', '256'),
                    ],
                    referralCode: 'A11260000036',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Share your impact screen', () {
    testWidgets('shows the reference layout', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      expect(find.text('Share your impact'), findsOneWidget);
      for (final s in ImpactStyle.values) {
        expect(find.text(s.label), findsOneWidget);
      }
      expect(find.text('Show earnings'), findsOneWidget);
      expect(find.textContaining('White typography'), findsOneWidget);
      // The photo belongs to the Photo look only.
      expect(find.textContaining('Background photo'), findsNothing);
      expect(find.text('Your referral code'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Save image'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      // Signature (Light Mint) is the default, with real numbers on it.
      expect(_card(tester).style, ImpactStyle.signature);
      expect(find.text('₹12,500'), findsOneWidget);
      expect(find.text('28'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the chips switch between the three card designs', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Minimal'));
      await tester.pumpAndSettle();
      expect(_card(tester).style, ImpactStyle.minimal);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(_card(tester).style, ImpactStyle.dark);

      await tester.tap(find.text('Signature'));
      await tester.pumpAndSettle();
      expect(_card(tester).style, ImpactStyle.signature);
    });

    testWidgets('Show earnings off removes the rupee figure from the card', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Show earnings'));
      await tester.pumpAndSettle();
      expect(find.text('₹12,500'), findsNothing);
      expect(find.text('Rating'), findsOneWidget);
    });

    testWidgets('Photo asks for a photo first, then shows it behind the card', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Photo'));
      await tester.pumpAndSettle();
      expect(_card(tester).style, ImpactStyle.photo);
      expect(_card(tester).photo, isNotNull);

      await tester.tap(find.textContaining('White typography'));
      await tester.pumpAndSettle();
      expect(_card(tester).whiteText, isTrue);
    });

    testWidgets(
      'Share draws a 1080x1920 picture and sends it with the referral code',
      (tester) async {
        await _phone(tester);
        Uint8List? sentPng;
        String? sentCaption;
        await tester.pumpWidget(
          _screen(
            share:
                ({
                  required Uint8List png,
                  required String caption,
                  Rect? origin,
                }) async {
                  sentPng = png;
                  sentCaption = caption;
                },
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Share'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 800)),
        );
        await tester.pumpAndSettle();

        expect(sentPng, isNotNull);
        late ui.Image image;
        await tester.runAsync(() async {
          image = (await (await ui.instantiateImageCodec(
            sentPng!,
          )).getNextFrame()).image;
        });
        expect(image.width, 1080);
        expect(image.height, 1920);
        expect(sentCaption, contains('UNS123'));
      },
    );

    testWidgets('Save image hands a PNG to the gallery saver', (tester) async {
      await _phone(tester);
      Uint8List? saved;
      await tester.pumpWidget(_screen(save: (png) async => saved = png));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save image'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 800)),
      );
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(saved!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(find.text('Saved to your photos'), findsOneWidget);
      // Let the toast's timer finish.
      await tester.pump(const Duration(seconds: 6));
    });
  });
}

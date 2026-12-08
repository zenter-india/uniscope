import 'dart:convert';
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

// Two looks of "Share your impact":
//  * Photo: the mentor's photo with only the details on top. The details can be
//    moved and resized, and snap to the middle.
//  * Transparent: a see-through card of just the details (white text, no photo),
//    saved with nothing behind it, to add over any photo in Instagram.

MentorDashboardStats _stats() => MentorDashboardStats(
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
  rating: 4.8,
  reviewCount: 3,
  recentSessions: const [],
);

// A 1×1 PNG, standing in for a photo the mentor picked.
final Uint8List _photo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// A solid, fully opaque picture, like a real photo (the 1×1 stand-in above is
/// slightly see-through).
Future<Uint8List> _opaquePhoto(
  WidgetTester tester, {
  Color color = const Color(0xFF3366AA),
}) async {
  late Uint8List bytes;
  await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    Canvas(
      recorder,
    ).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint()..color = color);
    final image = await recorder.endRecording().toImage(8, 8);
    bytes = (await image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
  });
  return bytes;
}

Widget _screen({ShareImageFn? share, SaveImageFn? save, Uint8List? photo}) {
  return ProviderScope(
    overrides: [
      mentorDashboardStatsProvider.overrideWith((ref) async => _stats()),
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
        pickPhoto: () async => photo ?? _photo,
      ),
    ),
  );
}

Future<void> _phone(WidgetTester tester, {double width = 390}) async {
  tester.view.physicalSize = Size(width * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

ImpactCard _card(WidgetTester tester) =>
    tester.widget<ImpactCard>(find.byType(ImpactCard));

/// The picture's size and where anything visible (not see-through) is.
class _Picture {
  _Picture(this.width, this.height, this.rgba);
  final int width, height;
  final Uint8List rgba;

  int alphaAt(int x, int y) => rgba[(y * width + x) * 4 + 3];

  /// Pixels in a box that are solid and white (white text), or solid and dark
  /// (navy text). Looks at every 2nd pixel each way.
  ({int white, int dark}) inkIn(int left, int top, int right, int bottom) {
    var white = 0, dark = 0;
    for (var y = top; y < bottom; y += 2) {
      for (var x = left; x < right; x += 2) {
        final i = (y * width + x) * 4;
        if (rgba[i + 3] < 200) continue;
        final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
        if (r > 230 && g > 230 && b > 230) white++;
        if (r < 60 && g < 80 && b < 130) dark++;
      }
    }
    return (white: white, dark: dark);
  }

  /// Box around the pixels that are not see-through, or null if none. Looks at
  /// every 4th pixel each way (accurate to a few pixels, and light on the CPU,
  /// which matters when many test files run at once).
  ({int top, int bottom, int left, int right})? get visible {
    var top = height, bottom = -1, left = width, right = -1;
    for (var y = 0; y < height; y += 4) {
      for (var x = 0; x < width; x += 4) {
        if (alphaAt(x, y) > 20) {
          if (y < top) top = y;
          if (y > bottom) bottom = y;
          if (x < left) left = x;
          if (x > right) right = x;
        }
      }
    }
    return bottom < 0
        ? null
        : (top: top, bottom: bottom, left: left, right: right);
  }
}

Future<_Picture> _decode(WidgetTester tester, Uint8List png) async {
  late _Picture picture;
  await tester.runAsync(() async {
    final image = (await (await ui.instantiateImageCodec(
      png,
    )).getNextFrame()).image;
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    picture = _Picture(image.width, image.height, bytes.buffer.asUint8List());
  });
  return picture;
}

/// Taps Save image and returns what was handed to the gallery saver.
Future<Uint8List> _save(
  WidgetTester tester,
  Uint8List? Function() saved,
) async {
  await tester.ensureVisible(find.text('Save image'));
  await tester.tap(find.text('Save image'));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pumpAndSettle();
  // Let the toast's timer finish.
  await tester.pump(const Duration(seconds: 6));
  return saved()!;
}

/// Picks the Photo look (which asks for a photo). Choosing the text colour
/// from the photo, and then decoding the photo to draw it, each take a moment
/// of real time, as they do on a phone before anyone taps Save.
Future<void> _pickPhotoLook(WidgetTester tester) async {
  await tester.tap(find.text('Photo'));
  await tester.pumpAndSettle();
  for (var i = 0; i < 2; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _pickTransparent(WidgetTester tester) async {
  await tester.tap(find.text('Transparent'));
  await tester.pumpAndSettle();
}

Future<void> _openMoveDetails(WidgetTester tester) async {
  await tester.ensureVisible(find.textContaining('drag and resize'));
  await tester.tap(find.textContaining('drag and resize'));
  await tester.pumpAndSettle();
}

/// Where the first number sits on the preview card, and how wide it is.
({double top, double width}) _earned(WidgetTester tester) {
  final f = find.text('₹12,500');
  // Measured from the top of the card, so scrolling the page does not matter.
  final card = tester.getTopLeft(find.byType(ImpactCard));
  return (
    top: tester.getTopLeft(f).dy - card.dy,
    width: tester.getBottomRight(f).dx - tester.getTopLeft(f).dx,
  );
}

void main() {
  // The real app font, so layout in these tests matches a phone.
  setUpAll(() async {
    final loader = FontLoader('Manrope');
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(rootBundle.load('assets/fonts/Manrope-$f.ttf'));
    }
    await loader.load();
  });

  group('clampDetailsPlacement', () {
    test('the starting placement is already on the card', () {
      expect(
        clampDetailsPlacement(const DetailsPlacement()),
        const DetailsPlacement(),
      );
    });

    test('the size stays within its limits', () {
      expect(
        clampDetailsPlacement(const DetailsPlacement(scale: 0.01)).scale,
        kDetailsMinScale,
      );
      expect(
        clampDetailsPlacement(const DetailsPlacement(scale: 9)).scale,
        kDetailsMaxScale,
      );
    });

    test('no edge of the details can leave the card', () {
      // The details cover x 80-1000, y 104-1728 of the 1080×1920 card, are
      // resized around its middle, then shifted.
      double edge(double v, double mid, double s) => mid + (v - mid) * s;
      for (final s in [0.1, 0.35, 0.72, 1.0, 1.1, 3.0]) {
        for (final off in const [
          Offset(-5, -5),
          Offset(5, 5),
          Offset(0, 0),
          Offset(0.3, -0.4),
          Offset(-0.2, 0.45),
        ]) {
          final p = clampDetailsPlacement(
            DetailsPlacement(scale: s, offset: off),
          );
          final dx = p.offset.dx * 1080, dy = p.offset.dy * 1920;
          expect(edge(80, 540, p.scale) + dx, greaterThanOrEqualTo(-0.01));
          expect(edge(1000, 540, p.scale) + dx, lessThanOrEqualTo(1080.01));
          expect(edge(104, 960, p.scale) + dy, greaterThanOrEqualTo(-0.01));
          expect(edge(1728, 960, p.scale) + dy, lessThanOrEqualTo(1920.01));
        }
      }
    });

    test('small details have room to move, big ones have less', () {
      final small = clampDetailsPlacement(
        const DetailsPlacement(scale: 0.4, offset: Offset(5, 5)),
      );
      final big = clampDetailsPlacement(
        const DetailsPlacement(scale: 1.1, offset: Offset(5, 5)),
      );
      expect(small.offset.dx, greaterThan(big.offset.dx));
      expect(small.offset.dy, greaterThan(big.offset.dy));
    });
  });

  group('snapping the details to the middle', () {
    const start = DetailsPlacement();

    test('the vertical middle shift really centres the details', () {
      for (final s in [0.4, 0.72, 1.0]) {
        final shift = detailsMiddleShiftY(s) * 1920;
        // The details cover y 104-1728; resized around 960, then shifted.
        final top = 960 + (104 - 960) * s + shift;
        final bottom = 960 + (1728 - 960) * s + shift;
        expect((top + bottom) / 2, closeTo(960, 0.01));
      }
    });

    test('moving sideways close to the middle snaps to it', () {
      final r = snapDetailsPlacement(
        const DetailsPlacement(offset: Offset(0.012, 0)),
        from: start,
      );
      expect(r.centredX, isTrue);
      expect(r.placement.offset.dx, 0);
    });

    test('far from the middle it moves freely, with no guide', () {
      final r = snapDetailsPlacement(
        const DetailsPlacement(offset: Offset(0.06, 0.1)),
        from: start,
      );
      expect(r.centredX, isFalse);
      expect(r.centredY, isFalse);
      expect(r.placement.offset.dx, closeTo(0.06, 1e-9));
    });

    test('moving up and down close to the middle snaps to the middle', () {
      const s = kDetailsDefaultScale;
      final middle = detailsMiddleShiftY(s);
      final r = snapDetailsPlacement(
        DetailsPlacement(offset: Offset(0, middle + 0.01)),
        from: const DetailsPlacement(offset: Offset(0, 0.2)),
      );
      expect(r.centredY, isTrue);
      expect(r.placement.offset.dy, closeTo(middle, 1e-9));
    });

    test('an axis that is not being moved never snaps', () {
      // Only sideways movement: the up-down position is left alone even
      // though it is close to the middle.
      final r = snapDetailsPlacement(
        const DetailsPlacement(offset: Offset(0.2, 0)),
        from: start,
      );
      expect(r.centredY, isFalse);
      expect(r.placement.offset.dy, 0);
    });
  });

  group('choosing white or navy text from the photo', () {
    testWidgets('a dark photo gets white text, a light one navy', (
      tester,
    ) async {
      final dark = await _opaquePhoto(tester, color: const Color(0xFF101820));
      final light = await _opaquePhoto(tester, color: const Color(0xFFF2EBDD));
      late bool darkWhite;
      late bool lightWhite;
      await tester.runAsync(() async {
        darkWhite = await photoPrefersWhiteText(dark);
        lightWhite = await photoPrefersWhiteText(light);
      });
      expect(darkWhite, isTrue);
      expect(lightWhite, isFalse);
    });

    testWidgets('something that is not a picture falls back to white', (
      tester,
    ) async {
      late bool white;
      await tester.runAsync(() async {
        white = await photoPrefersWhiteText(Uint8List.fromList([1, 2, 3]));
      });
      expect(white, isTrue);
    });
  });

  group('Photo look: the details on the photo', () {
    testWidgets('asks for a photo, then shows the details on it', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      await _pickPhotoLook(tester);
      expect(_card(tester).style, ImpactStyle.photo);
      expect(_card(tester).photo, isNotNull);
      expect(find.text('₹12,500'), findsOneWidget);
      expect(find.textContaining('drag and resize'), findsOneWidget);
      expect(find.text('Tap to move & resize'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the five look chips fit on a small phone', (tester) async {
      await _phone(tester, width: 360);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      for (final s in ImpactStyle.values) {
        expect(find.text(s.label), findsOneWidget);
        // Every name keeps the same full-size font (nothing is shrunk) and
        // fits inside its tile.
        expect(tester.widget<Text>(find.text(s.label)).style!.fontSize, 12.5);
        final tile = find.ancestor(
          of: find.text(s.label),
          matching: find.byType(InkWell),
        );
        expect(
          tester.getSize(find.text(s.label)).width,
          lessThan(tester.getSize(tile).width),
        );
      }
      await _pickPhotoLook(tester);
      await _pickTransparent(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the extra rows show only on the Photo look', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      expect(find.textContaining('drag and resize'), findsNothing);
      expect(find.text('Tap to move & resize'), findsNothing);
      expect(find.textContaining('Background photo'), findsNothing);

      await _pickPhotoLook(tester);
      expect(find.textContaining('drag and resize'), findsOneWidget);
      expect(find.textContaining('Background photo'), findsOneWidget);

      for (final other in ['Signature', 'Minimal', 'Dark', 'Transparent']) {
        await tester.tap(find.text(other));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Background photo'),
          findsNothing,
          reason: other,
        );
      }
      await tester.tap(find.text('Photo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Background photo'), findsOneWidget);

      await tester.tap(find.text('Minimal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('drag and resize'), findsNothing);
      expect(find.text('Tap to move & resize'), findsNothing);
    });

    testWidgets(
      'a dark photo switches the text to white, a light one to navy',
      (tester) async {
        await _phone(tester);
        final dark = await _opaquePhoto(tester, color: const Color(0xFF101820));
        await tester.pumpWidget(_screen(photo: dark));
        await tester.pumpAndSettle();
        await _pickPhotoLook(tester);
        expect(_card(tester).whiteText, isTrue);

        // A light photo, picked the same way on a fresh screen.
        final light = await _opaquePhoto(
          tester,
          color: const Color(0xFFF2EBDD),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_screen(photo: light));
        await tester.pumpAndSettle();
        await _pickPhotoLook(tester);
        expect(_card(tester).whiteText, isFalse);
      },
    );

    testWidgets('a tap on the preview opens Move details', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      await _pickPhotoLook(tester);

      await tester.tap(find.byType(ImpactCard));
      await tester.pumpAndSettle();
      expect(find.text('Move details'), findsOneWidget);
      expect(find.text('Drag to move · pinch to resize'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('saves the finished 1080x1920 picture, photo included', (
      tester,
    ) async {
      await _phone(tester);
      Uint8List? saved;
      final photo = await _opaquePhoto(tester);
      await tester.pumpWidget(
        _screen(save: (png) async => saved = png, photo: photo),
      );
      await tester.pumpAndSettle();
      await _pickPhotoLook(tester);

      final picture = await _decode(tester, await _save(tester, () => saved));
      expect(picture.width, 1080);
      expect(picture.height, 1920);
      // The photo covers every corner.
      expect(picture.alphaAt(2, 2), 255);
      expect(picture.alphaAt(1077, 1917), 255);
    });

    testWidgets('dragging moves the details and pinching resizes them', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      await _pickPhotoLook(tester);
      final start = _earned(tester);

      // Drag up: the details move up.
      await _openMoveDetails(tester);
      await tester.drag(find.byType(ImpactCard), const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final moved = _earned(tester);
      expect(moved.top, lessThan(start.top - 4));
      expect(moved.width, closeTo(start.width, 1));

      // Pinch out: the details get bigger.
      await _openMoveDetails(tester);
      final middle = tester.getCenter(find.byType(ImpactCard));
      final a = await tester.startGesture(
        middle - const Offset(10, 0),
        pointer: 1,
      );
      final b = await tester.startGesture(
        middle + const Offset(10, 0),
        pointer: 2,
      );
      await a.moveBy(const Offset(-40, 0));
      await b.moveBy(const Offset(40, 0));
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(_earned(tester).width, greaterThan(moved.width + 2));
    });

    testWidgets('Reset in Move details brings the details back', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      await _pickPhotoLook(tester);
      final start = _earned(tester);

      await _openMoveDetails(tester);
      await tester.drag(find.byType(ImpactCard), const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final after = _earned(tester);
      expect(after.top, closeTo(start.top, 1));
      expect(after.width, closeTo(start.width, 1));
    });
  });

  group('Transparent look: a see-through card of just the details', () {
    testWidgets('needs no photo and offers none', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      await _pickTransparent(tester);
      expect(_card(tester).style, ImpactStyle.transparent);
      expect(_card(tester).photo, isNull);
      expect(_card(tester).whiteText, isTrue);
      expect(find.text('₹12,500'), findsOneWidget);
      // No photo and no moving: those belong to the Photo look.
      expect(find.textContaining('Background photo'), findsNothing);
      expect(find.textContaining('drag and resize'), findsNothing);
      expect(find.text('Tap to move & resize'), findsNothing);
      expect(
        find.textContaining('Saves a see-through picture'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'saves a 1080x1585 PNG that is see-through around the details',
      (tester) async {
        await _phone(tester);
        Uint8List? saved;
        await tester.pumpWidget(_screen(save: (png) async => saved = png));
        await tester.pumpAndSettle();
        await _pickTransparent(tester);

        final png = await _save(tester, () => saved);
        expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
        final picture = await _decode(tester, png);
        expect(picture.width, 1080);
        expect(picture.height, 1585);
        // Nothing behind the details: the corners and the middle gaps are
        // see-through (the chequerboard is only in the preview).
        expect(picture.alphaAt(2, 2), 0);
        expect(picture.alphaAt(1077, 1582), 0);
        // Top: nothing above the headline, so no logo up there.
        expect(picture.alphaAt(200, 30), 0);
        expect(picture.alphaAt(1000, 40), 0);
        // The logo sits on its white tile at the bottom-left, under the pill.
        expect(picture.alphaAt(200, 1400), 255);
        expect(picture.alphaAt(700, 1400), 0);
        // The details are there, inside the picture and centred.
        final box = picture.visible!;
        expect(box.top, greaterThan(0));
        expect(box.bottom, lessThan(1584));
        expect((box.left + box.right) / 2, closeTo(540, 40));
      },
    );

    testWidgets('has the Signature design: logo, headline, numbers, referral', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      await _pickTransparent(tester);

      expect(find.text('Your experience.'), findsOneWidget);
      expect(find.text('Someone’s Future.'), findsOneWidget);
      expect(find.text('Earned'), findsOneWidget);
      expect(find.text('₹12,500'), findsOneWidget);
      expect(find.text('Refer now &'), findsOneWidget);
      expect(find.text('Unlock exclusive rewards'), findsOneWidget);
      expect(find.text('My referral code'), findsOneWidget);
      expect(find.text('UNS123'), findsWidgets);
    });

    testWidgets('has white text by default, so it shows on black', (
      tester,
    ) async {
      await _phone(tester);
      Uint8List? saved;
      await tester.pumpWidget(_screen(save: (png) async => saved = png));
      await tester.pumpAndSettle();
      await _pickTransparent(tester);

      final picture = await _decode(tester, await _save(tester, () => saved));
      // The first number ("₹12,500") sits in this box.
      final ink = picture.inkIn(80, 345, 560, 475);
      expect(ink.white, greaterThan(100));
      expect(ink.dark, 0);
    });

    testWidgets(
      'the text is always white, even after a light photo turned it navy',
      (tester) async {
        await _phone(tester);
        Uint8List? saved;
        final light = await _opaquePhoto(
          tester,
          color: const Color(0xFFF2EBDD),
        );
        await tester.pumpWidget(
          _screen(photo: light, save: (png) async => saved = png),
        );
        await tester.pumpAndSettle();
        // A light photo makes the Photo look navy ...
        await _pickPhotoLook(tester);
        expect(_card(tester).whiteText, isFalse);
        // ... but the see-through card stays white, with no switch to change it.
        await _pickTransparent(tester);
        expect(find.textContaining('White typography'), findsNothing);

        final picture = await _decode(tester, await _save(tester, () => saved));
        final ink = picture.inkIn(80, 345, 560, 475);
        expect(ink.white, greaterThan(100));
        expect(ink.dark, 0);
      },
    );

    testWidgets('the other looks still save the full 9:16 card', (
      tester,
    ) async {
      await _phone(tester);
      Uint8List? saved;
      await tester.pumpWidget(_screen(save: (png) async => saved = png));
      await tester.pumpAndSettle();
      await _pickTransparent(tester);
      await tester.tap(find.text('Minimal'));
      await tester.pumpAndSettle();
      expect(_card(tester).style, ImpactStyle.minimal);

      final picture = await _decode(tester, await _save(tester, () => saved));
      expect(picture.width, 1080);
      expect(picture.height, 1920);
      expect(picture.alphaAt(2, 2), 255);
    });
  });
}

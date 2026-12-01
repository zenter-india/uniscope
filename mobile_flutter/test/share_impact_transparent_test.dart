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

// The Transparent look of "Share your impact": only the details sit on the
// mentor's photo, they can be moved and resized, and the picture can be saved
// with the photo or as a see-through PNG of just the details.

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
Future<Uint8List> _opaquePhoto(WidgetTester tester) async {
  late Uint8List bytes;
  await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(
      const Rect.fromLTWH(0, 0, 8, 8),
      Paint()..color = const Color(0xFF3366AA),
    );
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

  /// Box around every pixel that is not see-through, or null if none.
  ({int top, int bottom, int left, int right})? get visible {
    var top = height, bottom = -1, left = width, right = -1;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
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

Future<void> _pickTransparent(WidgetTester tester) async {
  await tester.tap(find.text('Transparent'));
  await tester.pumpAndSettle();
  // Give the picked photo a moment to be decoded, as it has on a real phone
  // by the time anyone taps Save.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMoveDetails(WidgetTester tester) async {
  await tester.ensureVisible(find.textContaining('drag and resize'));
  await tester.tap(find.textContaining('drag and resize'));
  await tester.pumpAndSettle();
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

  group('Transparent look on the Share your impact screen', () {
    testWidgets('asks for a photo, then shows only the details on it', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      await _pickTransparent(tester);
      expect(_card(tester).style, ImpactStyle.transparent);
      expect(_card(tester).photo, isNotNull);
      expect(find.text('₹12,500'), findsOneWidget);
      expect(find.textContaining('drag and resize'), findsOneWidget);
      expect(find.text('Photo with details'), findsOneWidget);
      expect(find.text('Details only (PNG)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the five look chips fit on a small phone', (tester) async {
      await _phone(tester, width: 360);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      for (final s in ImpactStyle.values) {
        expect(find.text(s.label), findsOneWidget);
      }
      await _pickTransparent(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the extra rows show only on the Transparent look', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      expect(find.textContaining('drag and resize'), findsNothing);
      expect(find.text('Details only (PNG)'), findsNothing);

      await _pickTransparent(tester);
      expect(find.textContaining('drag and resize'), findsOneWidget);

      await tester.tap(find.text('Minimal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('drag and resize'), findsNothing);
    });

    testWidgets('Move details opens a page that explains the gestures', (
      tester,
    ) async {
      await _phone(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      await _pickTransparent(tester);

      await _openMoveDetails(tester);
      expect(find.text('Move details'), findsOneWidget);
      expect(find.text('Drag to move · pinch to resize'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('Photo with details saves a full picture, photo included', (
      tester,
    ) async {
      await _phone(tester);
      Uint8List? saved;
      final photo = await _opaquePhoto(tester);
      await tester.pumpWidget(
        _screen(save: (png) async => saved = png, photo: photo),
      );
      await tester.pumpAndSettle();
      await _pickTransparent(tester);

      final picture = await _decode(tester, await _save(tester, () => saved));
      expect(picture.width, 1080);
      expect(picture.height, 1920);
      // The photo covers every corner.
      expect(picture.alphaAt(2, 2), 255);
      expect(picture.alphaAt(1077, 1917), 255);
    });

    testWidgets(
      'Details only saves a see-through picture of just the details',
      (tester) async {
        await _phone(tester);
        Uint8List? saved;
        await tester.pumpWidget(_screen(save: (png) async => saved = png));
        await tester.pumpAndSettle();
        await _pickTransparent(tester);
        await tester.ensureVisible(find.text('Details only (PNG)'));
        await tester.tap(find.text('Details only (PNG)'));
        await tester.pumpAndSettle();

        final png = await _save(tester, () => saved);
        expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
        final picture = await _decode(tester, png);
        expect(picture.width, 1080);
        expect(picture.height, 1920);
        // Nothing behind the details: the corners are see-through...
        expect(picture.alphaAt(2, 2), 0);
        expect(picture.alphaAt(1077, 1917), 0);
        // ...and the details are there, inside the picture, not filling it.
        final box = picture.visible!;
        expect(box.top, greaterThan(0));
        expect(box.bottom, lessThan(1919));
        expect(box.left, greaterThan(0));
        expect(box.right, lessThan(1079));
      },
    );

    testWidgets('dragging moves the details and pinching resizes them', (
      tester,
    ) async {
      await _phone(tester);
      Uint8List? saved;
      await tester.pumpWidget(_screen(save: (png) async => saved = png));
      await tester.pumpAndSettle();
      await _pickTransparent(tester);
      await tester.ensureVisible(find.text('Details only (PNG)'));
      await tester.tap(find.text('Details only (PNG)'));
      await tester.pumpAndSettle();

      final start = (await _decode(
        tester,
        await _save(tester, () => saved),
      )).visible!;

      // Drag up: the details move up.
      await _openMoveDetails(tester);
      await tester.drag(find.byType(ImpactCard), const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final moved = (await _decode(
        tester,
        await _save(tester, () => saved),
      )).visible!;
      expect(moved.top, lessThan(start.top));
      expect(moved.right - moved.left, closeTo(start.right - start.left, 2));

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
      final bigger = (await _decode(
        tester,
        await _save(tester, () => saved),
      )).visible!;
      expect(bigger.right - bigger.left, greaterThan(moved.right - moved.left));
    });

    testWidgets('Reset in Move details brings the details back', (
      tester,
    ) async {
      await _phone(tester);
      Uint8List? saved;
      await tester.pumpWidget(_screen(save: (png) async => saved = png));
      await tester.pumpAndSettle();
      await _pickTransparent(tester);
      await tester.ensureVisible(find.text('Details only (PNG)'));
      await tester.tap(find.text('Details only (PNG)'));
      await tester.pumpAndSettle();
      final start = (await _decode(
        tester,
        await _save(tester, () => saved),
      )).visible!;

      await _openMoveDetails(tester);
      await tester.drag(find.byType(ImpactCard), const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final after = (await _decode(
        tester,
        await _save(tester, () => saved),
      )).visible!;
      expect(after.top, start.top);
      expect(after.left, start.left);
    });
  });
}

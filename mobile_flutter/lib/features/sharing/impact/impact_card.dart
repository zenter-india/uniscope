import 'package:flutter/material.dart';

/// The looks of the "Share your impact" card.
///
/// - [signature] — Light Mint, the default.
/// - [minimal] — Pure White.
/// - [dark] — Dark Navy.
/// - [photo] — the mentor's own photo with only the details on top (no panel,
///   no tint); the details can be moved and resized.
/// - [transparent] — a see-through card of just the details, to save and add
///   over any photo in Instagram and the like. No photo.
enum ImpactStyle {
  signature('Signature'),
  minimal('Minimal'),
  dark('Dark'),
  photo('Photo'),
  transparent('Transparent');

  const ImpactStyle(this.label);
  final String label;
}

/// One "small label over a big number" cell.
class ImpactStat {
  const ImpactStat(this.label, this.value);
  final String label;
  final String value;
}

/// What the card says: four numbers and the referral code.
class ImpactCardData {
  const ImpactCardData({required this.stats, required this.referralCode});

  /// Exactly four, in the order top-left, top-right, bottom-left, bottom-right.
  final List<ImpactStat> stats;
  final String referralCode;
}

/// How the background photo sits behind the card: zoom (1 = fills the card)
/// and a shift measured in card widths/heights, so it looks the same at any
/// size.
class PhotoAdjust {
  const PhotoAdjust({this.scale = 1, this.offset = Offset.zero});
  final double scale;
  final Offset offset;

  PhotoAdjust copyWith({double? scale, Offset? offset}) =>
      PhotoAdjust(scale: scale ?? this.scale, offset: offset ?? this.offset);
}

/// Smallest and largest size of the details on the Transparent card
/// (1 = the full card layout), and the size they start at.
const double kDetailsMinScale = 0.35;
const double kDetailsMaxScale = 1.1;
const double kDetailsDefaultScale = 0.72;

/// Where the details sit on the [ImpactStyle.photo] card: their size
/// and a shift measured in card widths/heights, so it looks the same at any
/// size.
class DetailsPlacement {
  const DetailsPlacement({
    this.scale = kDetailsDefaultScale,
    this.offset = Offset.zero,
  });
  final double scale;
  final Offset offset;

  DetailsPlacement copyWith({double? scale, Offset? offset}) =>
      DetailsPlacement(
        scale: scale ?? this.scale,
        offset: offset ?? this.offset,
      );

  @override
  bool operator ==(Object other) =>
      other is DetailsPlacement &&
      other.scale == scale &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(scale, offset);
}

// A small gap the details keep from the card's edges (on the 1080×1920 canvas),
// so a border is never flush against, or cut by, the edge of the picture.
const double _kEdgeGap = 24;

// The details block covers x 80-1000 and y 104-1728 of the 1080×1920 canvas.
const double _kBlockLeft = 80;
const double _kBlockRight = 1000;
const double _kBlockTop = 104;
const double _kBlockBottom = 1728;

/// Keeps the details on the card: the size within its limits, and the shift
/// small enough that no edge of the block leaves the picture.
DetailsPlacement clampDetailsPlacement(DetailsPlacement p) {
  final s = p.scale.clamp(kDetailsMinScale, kDetailsMaxScale).toDouble();
  // The block is resized around the middle of the card, then shifted.
  final left = _kW / 2 + (_kBlockLeft - _kW / 2) * s;
  final right = _kW / 2 + (_kBlockRight - _kW / 2) * s;
  final top = _kH / 2 + (_kBlockTop - _kH / 2) * s;
  final bottom = _kH / 2 + (_kBlockBottom - _kH / 2) * s;
  double fit(double shift, double lowest, double highest) =>
      lowest > highest ? 0 : shift.clamp(lowest, highest).toDouble();
  final dx =
      fit(p.offset.dx * _kW, _kEdgeGap - left, _kW - _kEdgeGap - right) / _kW;
  final dy =
      fit(p.offset.dy * _kH, _kEdgeGap - top, _kH - _kEdgeGap - bottom) / _kH;
  return DetailsPlacement(scale: s, offset: Offset(dx, dy));
}

/// How close to the middle of the card (as a fraction of its width or height)
/// the details must come before they snap to it.
const double kDetailsSnap = 0.025;

/// The vertical shift that puts the details in the middle of the card, from
/// top to bottom, for a given size.
double detailsMiddleShiftY(double scale) {
  final centre = _kH / 2 + ((_kBlockTop + _kBlockBottom) / 2 - _kH / 2) * scale;
  return (_kH / 2 - centre) / _kH;
}

/// Keeps the details on the card and, like a guide line, pulls them to the
/// middle when they come close to it. It only snaps along a direction the
/// person is actually moving them in, [from] being where they were when the
/// gesture began. [centredX] / [centredY] say which guide to show.
({DetailsPlacement placement, bool centredX, bool centredY})
snapDetailsPlacement(DetailsPlacement raw, {required DetailsPlacement from}) {
  final p = clampDetailsPlacement(raw);
  var dx = p.offset.dx;
  var dy = p.offset.dy;
  final middleY = detailsMiddleShiftY(p.scale);
  final movedX = (dx - from.offset.dx).abs() > 0.004;
  final movedY = (dy - from.offset.dy).abs() > 0.004;
  final centredX = movedX && dx.abs() < kDetailsSnap;
  final centredY = movedY && (dy - middleY).abs() < kDetailsSnap;
  if (centredX) dx = 0;
  if (centredY) dy = middleY;
  return (
    placement: clampDetailsPlacement(
      DetailsPlacement(scale: p.scale, offset: Offset(dx, dy)),
    ),
    centredX: centredX,
    centredY: centredY,
  );
}

/// "₹12,500" — Indian digit grouping (₹1,25,000).
String formatRupeesIndian(num rupees) {
  final digits = rupees.round().abs().toString();
  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$last3';
  }
  return '${rupees < 0 ? '-' : ''}₹$grouped';
}

const double _kW = 1080;
const double _kH = 1920;

// The Photo and Transparent looks share one block of details, left-aligned:
// the headline, the four numbers, "Refer now & Unlock exclusive rewards", the
// code pill and the logo on its white tile at the bottom-left. Its positions are
// the Signature ones moved up by a fixed amount, since the logo is no longer at
// the top. On the 9:16 Photo card that is _kPhotoDy; the Transparent card is a
// compact one of its own (1080×_kTH) with the whole block moved further up.
const double _kPhotoDy = -200;
const double _kTDy = -521;
const double _kTH = 1585;
const _kNavy = Color(0xFF001A46);
const _kTeal = Color(0xFF4C9E97);

/// Colours and per-design measurements. Everything is on the 1080×1920
/// canvas of the reference cards.
class _Look {
  const _Look({
    required this.bgColors,
    required this.topFill,
    required this.topInner,
    required this.ring,
    required this.bottomOuter,
    required this.bottomInner,
    required this.headline,
    required this.label,
    required this.value,
    required this.referText,
    required this.pillFill,
    required this.pillBorder,
    required this.pillDivider,
    required this.chip,
    required this.chipText,
    required this.slash,
    required this.rule,
    required this.bar,
    required this.chipLogo,
    required this.headlineY,
    required this.labelY,
    required this.valueY,
    required this.barY,
    this.textShadow,
  });

  final List<Color> bgColors;
  final Color topFill, topInner, ring, bottomOuter, bottomInner;
  final Color headline, label, value, referText;
  final Color pillFill, pillBorder, pillDivider, chip, chipText;
  final Color slash, rule, bar;

  /// True: the logo sits on a white rounded tile (dark cards).
  final bool chipLogo;

  /// Vertical centres of the two headline lines, of the two label rows and of
  /// the two value rows.
  final List<double> headlineY, labelY, valueY;
  final double barY;

  /// A soft shadow behind the loose text, so it stays readable on any photo.
  /// Null: no shadow.
  final Color? textShadow;
}

const _mint = _Look(
  bgColors: [Color(0xFFF9FCFB), Color(0xFFEFF8F6), Color(0xFFE6F3F1)],
  topFill: Color(0xFFE9F3F2),
  topInner: Color(0xFFE3F0EF),
  ring: Color(0xFFCDE5E2),
  bottomOuter: Color(0xFFDEEFED),
  bottomInner: Color(0xFFD5E9E7),
  headline: _kNavy,
  label: Color(0xFF5E6D66),
  value: Color(0xFF0A2438),
  referText: _kNavy,
  pillFill: Color(0xFFF0F7F6),
  pillBorder: _kTeal,
  pillDivider: Color(0xFF9DB0B2),
  chip: Color(0xFFD3EBE7),
  chipText: Color(0xFF1F5A54),
  slash: _kTeal,
  rule: Color(0xFFCDD9DD),
  bar: _kTeal,
  chipLogo: false,
  headlineY: [578, 664],
  labelY: [815, 1152],
  valueY: [897, 1233],
  barY: 379,
);

const _white = _Look(
  bgColors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
  topFill: Color(0xFFF9FCFB),
  topInner: Color(0xFFF5FAF9),
  ring: Color(0xFFEAF1F0),
  bottomOuter: Color(0xFFF9FCFB),
  bottomInner: Color(0xFFF5FAF9),
  headline: _kNavy,
  label: Color(0xFF5E6D66),
  value: Color(0xFF0A2438),
  referText: _kNavy,
  pillFill: Color(0xFFF9FCFB),
  pillBorder: _kTeal,
  pillDivider: Color(0xFFB8C6C6),
  chip: Color(0xFFE6F3F1),
  chipText: Color(0xFF1F5A54),
  slash: _kTeal,
  rule: Color(0xFFE0E3E9),
  bar: _kTeal,
  chipLogo: false,
  headlineY: [578, 664],
  labelY: [815, 1152],
  valueY: [897, 1233],
  barY: 379,
);

const _navy = _Look(
  bgColors: [Color(0xFF001A48), Color(0xFF00153B), Color(0xFF000F2C)],
  topFill: Color(0xFF092549),
  topInner: Color(0xFF112D51),
  ring: Color(0xFF1E3D63),
  bottomOuter: Color(0xFF08213F),
  bottomInner: Color(0xFF102741),
  headline: Colors.white,
  label: Color(0xFFB8CBE5),
  value: Colors.white,
  referText: Colors.white,
  pillFill: Color(0xFF112842),
  pillBorder: Color(0xFF8FBAC9),
  pillDivider: Color(0xFF6F86A3),
  chip: Color(0xFFE7F2F1),
  chipText: Color(0xFF18544B),
  slash: Color(0xFF7CC4BC),
  rule: Color(0xFF2A3D60),
  bar: Color(0xFF7CC4BC),
  chipLogo: true,
  headlineY: [620, 706],
  labelY: [848, 1163],
  valueY: [930, 1245],
  barY: 423,
);

/// Photo cards: the navy card's layout over the photo, text white or navy.
_Look _photoLook({required bool whiteText, bool shadow = false}) => _Look(
  bgColors: const [Color(0xFFF9FCFB), Color(0xFFEFF8F6), Color(0xFFE6F3F1)],
  topFill: Colors.transparent,
  topInner: Colors.transparent,
  ring: Colors.transparent,
  bottomOuter: Colors.transparent,
  bottomInner: Colors.transparent,
  headline: whiteText ? Colors.white : _kNavy,
  label: whiteText ? const Color(0xFFE3ECF6) : const Color(0xFF3F4E57),
  value: whiteText ? Colors.white : const Color(0xFF0A2438),
  referText: whiteText ? Colors.white : _kNavy,
  pillFill: whiteText ? const Color(0x59000000) : const Color(0x8CFFFFFF),
  pillBorder: whiteText ? const Color(0xB3FFFFFF) : _kTeal,
  pillDivider: whiteText ? const Color(0x80FFFFFF) : const Color(0xFF8FA0A2),
  chip: const Color(0xFFE7F2F1),
  chipText: const Color(0xFF18544B),
  slash: whiteText ? const Color(0xFFBFE6E1) : _kTeal,
  rule: whiteText ? const Color(0x4DFFFFFF) : const Color(0x4D001A46),
  bar: whiteText ? const Color(0xFFBFE6E1) : _kTeal,
  chipLogo: true,
  headlineY: const [620, 706],
  labelY: const [848, 1163],
  valueY: const [930, 1245],
  barY: 423,
  textShadow: shadow
      ? (whiteText ? const Color(0x73000000) : const Color(0x66FFFFFF))
      : null,
);

/// The 9:16 "Share your impact" card. It lays everything out on a 1080×1920
/// canvas and scales to the width it is given, so the on-screen preview and
/// the saved/shared image are the same picture.
class ImpactCard extends StatelessWidget {
  const ImpactCard({
    super.key,
    required this.data,
    this.style = ImpactStyle.signature,
    this.photo,
    this.photoAdjust = const PhotoAdjust(),
    this.whiteText = true,
    this.detailsPlacement = const DetailsPlacement(),
    this.detailsBoundaryKey,
  });

  final ImpactCardData data;
  final ImpactStyle style;

  /// The background for [ImpactStyle.photo]. The Transparent look has none.
  final ImageProvider? photo;
  final PhotoAdjust photoAdjust;

  /// Photo and Transparent styles: white text (for dark photos and for the
  /// see-through card) or navy (for light ones).
  final bool whiteText;

  /// Photo style only: where the details sit on the photo.
  final DetailsPlacement detailsPlacement;

  /// Photo and Transparent styles: a boundary around just the details, with
  /// nothing behind them, so they can be drawn as a see-through picture.
  final GlobalKey? detailsBoundaryKey;

  _Look get _look => switch (style) {
    ImpactStyle.signature => _mint,
    ImpactStyle.minimal => _white,
    ImpactStyle.dark => _navy,
    ImpactStyle.photo => _photoLook(whiteText: whiteText, shadow: true),
    // Always white with a soft shadow, like Strava's: the card is made to sit
    // on top of a photo (or on the black some gallery apps put behind a PNG),
    // and dark text disappears on both.
    ImpactStyle.transparent => _photoLook(whiteText: true, shadow: true),
  };

  @override
  Widget build(BuildContext context) {
    // The Transparent card is a compact one of its own; the rest are 9:16.
    final canvasH = style == ImpactStyle.transparent ? _kTH : _kH;
    return AspectRatio(
      aspectRatio: _kW / canvasH,
      child: LayoutBuilder(
        builder: (context, box) {
          final u = box.maxWidth / _kW;
          return ClipRect(
            child: SizedBox(
              width: box.maxWidth,
              height: box.maxWidth * canvasH / _kW,
              child: style == ImpactStyle.transparent
                  ? _transparentContent(u)
                  : _content(u),
            ),
          );
        },
      ),
    );
  }

  /// The Transparent look: a card of just the details, with its own compact
  /// layout on a 1080×1585 canvas. The preview draws it on a chequerboard; what
  /// is saved or shared (the boundary around the details) has nothing behind it,
  /// so it can be added over any photo in Instagram and the like.
  Widget _transparentContent(double u) {
    return Stack(
      children: [
        // Only the preview shows the chequerboard: it is outside the boundary
        // below, so it is never part of what is saved or shared.
        Positioned.fill(
          child: CustomPaint(painter: _CheckerPainter(dark: true)),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            key: detailsBoundaryKey,
            child: SizedBox.expand(
              child: Stack(children: _detailsBlock(u, dy: _kTDy)),
            ),
          ),
        ),
      ],
    );
  }

  /// The details shared by the Photo and Transparent looks, left-aligned, with
  /// the logo on its white tile at the bottom-left. [dy] moves the whole block
  /// up from its Signature positions.
  List<Widget> _detailsBlock(double u, {required double dy}) {
    final look = _look;
    // White text (the see-through card always, the Photo look when chosen) gets
    // a dark shadow so it reads on a bright photo; navy text gets a light glow.
    final white = style == ImpactStyle.transparent || whiteText;
    final shadows = white
        ? [
            Shadow(
              color: const Color(0x8C000000),
              blurRadius: 16 * u,
              offset: Offset(0, 3 * u),
            ),
            Shadow(
              color: const Color(0x59000000),
              blurRadius: 4 * u,
              offset: Offset(0, 1 * u),
            ),
          ]
        : [
            Shadow(
              color: look.textShadow ?? const Color(0x66FFFFFF),
              blurRadius: 14 * u,
              offset: Offset(0, 3 * u),
            ),
          ];
    // Dividers a little stronger on a photo, to show on bright ones.
    final rule = white ? const Color(0xA6FFFFFF) : look.rule;

    Widget text(
      String s, {
      required double x,
      required double yCenter,
      required double fontSize,
      required Color color,
      required double width,
      FontWeight weight = FontWeight.w400,
      double boxHeight = 110,
    }) {
      return Positioned(
        left: x * u,
        top: (yCenter + dy - boxHeight / 2) * u,
        width: width * u,
        height: boxHeight * u,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              s,
              maxLines: 1,
              style: TextStyle(
                fontSize: fontSize * u,
                color: color,
                fontWeight: weight,
                height: 1.1,
                shadows: shadows,
              ),
            ),
          ),
        ),
      );
    }

    double y(double v) => v + dy;

    return <Widget>[
      text(
        'Your experience.',
        x: 80,
        yCenter: 620,
        fontSize: 78,
        color: look.headline,
        weight: FontWeight.w800,
        width: 920,
      ),
      text(
        'Someone’s Future.',
        x: 80,
        yCenter: 706,
        fontSize: 78,
        color: look.headline,
        weight: FontWeight.w800,
        width: 920,
      ),

      // The four numbers, two columns.
      for (var i = 0; i < 4; i++) ...[
        text(
          data.stats[i].label,
          x: i.isEven ? 80 : 602,
          yCenter: i < 2 ? 848 : 1163,
          fontSize: 44,
          color: look.label,
          weight: FontWeight.w500,
          width: i.isEven ? 480 : 398,
          boxHeight: 60,
        ),
        text(
          data.stats[i].value,
          x: i.isEven ? 80 : 602,
          yCenter: i < 2 ? 930 : 1245,
          fontSize: 104,
          color: look.value,
          weight: FontWeight.w800,
          width: i.isEven ? 480 : 398,
          boxHeight: 130,
        ),
      ],

      // The line above the referral block.
      Positioned(
        left: 80 * u,
        top: y(1414) * u,
        width: 920 * u,
        height: (2 * u).clamp(1, 4),
        child: ColoredBox(color: rule),
      ),

      // "Refer now & Unlock exclusive rewards" with the slashes.
      text(
        'Refer now &',
        x: 80,
        yCenter: 1490,
        fontSize: 48,
        color: look.referText,
        weight: FontWeight.w700,
        width: 700,
        boxHeight: 64,
      ),
      text(
        'Unlock exclusive rewards',
        x: 80,
        yCenter: 1548,
        fontSize: 48,
        color: look.referText,
        weight: FontWeight.w700,
        width: 800,
        boxHeight: 64,
      ),
      Positioned(
        left: 925 * u,
        top: y(1465) * u,
        width: 90 * u,
        height: 52 * u,
        child: CustomPaint(painter: _SlashPainter(look.slash, u)),
      ),

      // Referral pill: "My referral code" and the code.
      Positioned(
        left: 80 * u,
        top: y(1613) * u,
        width: 920 * u,
        height: 115 * u,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.pillFill,
            border: Border.all(color: look.pillBorder, width: 2.5 * u),
            borderRadius: BorderRadius.circular(57.5 * u),
          ),
        ),
      ),
      text(
        'My referral code',
        x: 118,
        yCenter: 1670,
        fontSize: 34,
        color: look.referText,
        weight: FontWeight.w500,
        width: 580,
        boxHeight: 50,
      ),
      Positioned(
        left: 720 * u,
        top: y(1636) * u,
        width: (2 * u).clamp(1, 3),
        height: 70 * u,
        child: ColoredBox(color: look.pillDivider),
      ),
      Positioned(
        left: 734 * u,
        top: y(1625) * u,
        width: 254 * u,
        height: 93 * u,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.chip,
            borderRadius: BorderRadius.circular(46.5 * u),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18 * u),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  data.referralCode,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 46 * u,
                    color: look.chipText,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3 * u,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),

      // Logo on its white tile (so it shows on any photo), at the bottom-left
      // under the referral pill.
      Positioned(
        left: 80 * u,
        top: (y(1728) + 60) * u,
        width: 300 * u,
        height: 262 * u,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24 * u),
          ),
          child: Center(
            child: Image.asset(
              'assets/logo/uniscope_logo_tight.png',
              width: 250 * u,
              height: 185 * u,
            ),
          ),
        ),
      ),
    ];
  }

  Widget _content(double u) {
    final look = _look;
    final isPhoto = style == ImpactStyle.photo;
    final w = _kW * u;
    final h = _kH * u;

    Widget text(
      String s, {
      required double x,
      required double yCenter,
      required double fontSize,
      required Color color,
      FontWeight weight = FontWeight.w400,
      double width = 920,
      double boxHeight = 110,
      double letterSpacing = 0,
      Alignment align = Alignment.centerLeft,
    }) {
      return Positioned(
        left: x * u,
        top: (yCenter - boxHeight / 2) * u,
        width: width * u,
        height: boxHeight * u,
        child: Align(
          alignment: align,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: align,
            child: Text(
              s,
              maxLines: 1,
              style: TextStyle(
                fontSize: fontSize * u,
                color: color,
                fontWeight: weight,
                height: 1.1,
                letterSpacing: letterSpacing * u,
                shadows: look.textShadow == null
                    ? null
                    : [
                        Shadow(
                          color: look.textShadow!,
                          blurRadius: 14 * u,
                          offset: Offset(0, 3 * u),
                        ),
                      ],
              ),
            ),
          ),
        ),
      );
    }

    final logoW = look.chipLogo ? 290.0 : 300.0;
    final logoH = logoW / 1.351;

    // Everything on the card except its background. On the Transparent look
    // this whole group can be moved and resized, and drawn on its own.
    final foreground = isPhoto
        ? _detailsBlock(u, dy: _kPhotoDy)
        : <Widget>[
            // Logo (+ short bar under it).
            if (look.chipLogo)
              Positioned(
                left: 80 * u,
                top: 104 * u,
                width: 344 * u,
                height: 299 * u,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28 * u),
                  ),
                  child: Center(
                    child: Image.asset(
                      'assets/logo/uniscope_logo_tight.png',
                      width: logoW * u,
                      height: logoH * u,
                    ),
                  ),
                ),
              )
            else
              Positioned(
                left: 80 * u,
                top: 128 * u,
                width: logoW * u,
                height: logoH * u,
                child: Image.asset('assets/logo/uniscope_logo_tight.png'),
              ),
            Positioned(
              left: 80 * u,
              top: look.barY * u,
              width: 72 * u,
              height: 8 * u,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: look.bar,
                  borderRadius: BorderRadius.circular(4 * u),
                ),
              ),
            ),

            // Headline.
            text(
              'Your experience.',
              x: 80,
              yCenter: look.headlineY[0],
              fontSize: 78,
              color: look.headline,
              weight: FontWeight.w800,
            ),
            text(
              'Someone’s Future.',
              x: 80,
              yCenter: look.headlineY[1],
              fontSize: 78,
              color: look.headline,
              weight: FontWeight.w800,
            ),

            // 2×2 numbers.
            for (var i = 0; i < 4; i++) ...[
              text(
                data.stats[i].label,
                x: i.isEven ? 80 : 602,
                yCenter: look.labelY[i ~/ 2],
                fontSize: 44,
                color: look.label,
                width: i.isEven ? 480 : 398,
                boxHeight: 60,
              ),
              text(
                data.stats[i].value,
                x: i.isEven ? 80 : 602,
                yCenter: look.valueY[i ~/ 2],
                fontSize: 104,
                color: look.value,
                weight: FontWeight.w800,
                width: i.isEven ? 480 : 398,
                boxHeight: 130,
              ),
            ],

            // Rule above the referral block.
            Positioned(
              left: 80 * u,
              top: 1414 * u,
              width: 920 * u,
              height: (2 * u).clamp(1, 4),
              child: ColoredBox(color: look.rule),
            ),

            // "Refer now & Unlock exclusive rewards" + slashes.
            text(
              'Refer now &',
              x: 80,
              yCenter: 1490,
              fontSize: 48,
              color: look.referText,
              weight: FontWeight.w700,
              width: 700,
              boxHeight: 64,
            ),
            text(
              'Unlock exclusive rewards',
              x: 80,
              yCenter: 1548,
              fontSize: 48,
              color: look.referText,
              weight: FontWeight.w700,
              width: 800,
              boxHeight: 64,
            ),
            Positioned(
              left: 925 * u,
              top: 1465 * u,
              width: 90 * u,
              height: 52 * u,
              child: CustomPaint(painter: _SlashPainter(look.slash, u)),
            ),

            // Referral pill.
            Positioned(
              left: 80 * u,
              top: 1613 * u,
              width: 920 * u,
              height: 115 * u,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: look.pillFill,
                  border: Border.all(color: look.pillBorder, width: 2.5 * u),
                  borderRadius: BorderRadius.circular(57.5 * u),
                ),
              ),
            ),
            text(
              'My referral code',
              x: 118,
              yCenter: 1670,
              fontSize: 34,
              color: look.referText,
              weight: FontWeight.w500,
              width: 580,
              boxHeight: 50,
            ),
            Positioned(
              left: 720 * u,
              top: 1636 * u,
              width: (2 * u).clamp(1, 3),
              height: 70 * u,
              child: ColoredBox(color: look.pillDivider),
            ),
            Positioned(
              left: 734 * u,
              top: 1625 * u,
              width: 254 * u,
              height: 93 * u,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: look.chip,
                  borderRadius: BorderRadius.circular(46.5 * u),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18 * u),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        data.referralCode,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 46 * u,
                          color: look.chipText,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3 * u,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ];

    final background = Positioned.fill(
      child: isPhoto
          ? _photoBackground(w, h)
          : DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: look.bgColors,
                ),
              ),
            ),
    );

    if (style == ImpactStyle.photo) {
      final p = clampDetailsPlacement(detailsPlacement);
      return Stack(
        children: [
          background,
          Positioned.fill(
            // Only the details are inside this boundary, so drawing it gives
            // a picture that is see-through everywhere else.
            child: RepaintBoundary(
              key: detailsBoundaryKey,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(p.offset.dx * w, p.offset.dy * h, 0, 1)
                  ..scaleByDouble(p.scale, p.scale, 1, 1),
                child: SizedBox(
                  width: w,
                  height: h,
                  child: Stack(children: foreground),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Stack(
      children: [
        background,
        if (!isPhoto)
          Positioned.fill(
            child: CustomPaint(painter: _CirclesPainter(look, u)),
          ),
        ...foreground,
      ],
    );
  }

  /// The photo (cover-fitted, then zoomed/shifted), left as it is, or the mint
  /// look when no photo is chosen yet. The text carries its own soft shadow,
  /// so there is no tint over the photo.
  Widget _photoBackground(double w, double h) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (photo == null)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF9FCFB), Color(0xFFD4E9E7)],
              ),
            ),
          )
        else
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translateByDouble(
                photoAdjust.offset.dx * w,
                photoAdjust.offset.dy * h,
                0,
                1,
              )
              ..scaleByDouble(photoAdjust.scale, photoAdjust.scale, 1, 1),
            child: Image(image: photo!, fit: BoxFit.cover, width: w, height: h),
          ),
      ],
    );
  }
}

/// The chequerboard a see-through picture is drawn on. Dark when the text is
/// white (so white text can be seen on it), light when the text is navy.
class _CheckerPainter extends CustomPainter {
  const _CheckerPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 24;
    final a = Paint()
      ..color = dark ? const Color(0xFF3B3B3B) : const Color(0xFFF4F4F4);
    final b = Paint()
      ..color = dark ? const Color(0xFF2A2A2A) : const Color(0xFFDADADA);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = 0; x * cell < size.width; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell, cell),
          (x + y).isEven ? a : b,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter old) => old.dark != dark;
}

/// The soft circles from the reference: a big one with a thin ring and a
/// smaller one in the top-right, and a pair in the bottom-left.
class _CirclesPainter extends CustomPainter {
  _CirclesPainter(this.look, this.u);
  final _Look look;
  final double u;

  @override
  void paint(Canvas canvas, Size size) {
    Paint fill(Color c) => Paint()..color = c;
    final ring = Paint()
      ..color = look.ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = (2.5 * u).clamp(0.8, 4);

    final top = Offset(940 * u, 100 * u);
    canvas.drawCircle(top, 520 * u, fill(look.topFill));
    canvas.drawCircle(top, 350 * u, ring);
    canvas.drawCircle(top, 250 * u, fill(look.topInner));

    final bottom = Offset(0, 1960 * u);
    canvas.drawCircle(bottom, 560 * u, fill(look.bottomOuter));
    canvas.drawCircle(bottom, 440 * u, ring);
    canvas.drawCircle(bottom, 330 * u, fill(look.bottomInner));
  }

  @override
  bool shouldRepaint(_CirclesPainter old) => old.look != look || old.u != u;
}

/// The "///" mark beside "Refer now": three leaning strokes that fade.
class _SlashPainter extends CustomPainter {
  _SlashPainter(this.color, this.u);
  final Color color;
  final double u;

  @override
  void paint(Canvas canvas, Size size) {
    const alphas = [1.0, 0.7, 0.4];
    for (var i = 0; i < 3; i++) {
      final p = Paint()
        ..color = color.withValues(alpha: color.a * alphas[i])
        ..strokeWidth = 8 * u
        ..strokeCap = StrokeCap.round;
      final x = (8 + i * 25) * u;
      canvas.drawLine(Offset(x, 47 * u), Offset(x + 18 * u, 5 * u), p);
    }
  }

  @override
  bool shouldRepaint(_SlashPainter old) => old.color != color || old.u != u;
}

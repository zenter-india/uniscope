import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'scope_post.dart';

/// The Uniscope reaction icons, drawn in code (no image files): a soft circle
/// in the reaction's colour with a simple glyph on it, built from the logo's
/// shapes (the lens, the cap, the campus). They stay sharp at any size, from
/// the 22 px stack under a post to the 44 px picker.
///
///  Spark      a four-point sparkle
///  Clear view the scope lens with a glint
///  Guided me  a compass
///  Got in     the graduation cap
///  Backed     a shield with a tick
///  Been there two overlapping circles
///  Loved it   a heart inside the lens
///  Honest take a sealed badge with a tick
class ReactionBadge extends StatelessWidget {
  const ReactionBadge(this.reaction, {super.key, this.size = 28});

  final Reaction reaction;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = reaction.shown;
    return Semantics(
      label: r.label,
      image: true,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: ReactionPainter(r),
        ),
      ),
    );
  }
}

/// Paints one reaction on a 56 x 56 grid, scaled to fit.
class ReactionPainter extends CustomPainter {
  const ReactionPainter(this.reaction);
  final Reaction reaction;

  static const _grid = 56.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _grid, size.height / _grid);
    final color = reaction.color;
    canvas.drawCircle(const Offset(28, 28), 28, Paint()..color = reaction.tint);

    Paint stroke(double w) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    Path poly(List<Offset> pts, {bool close = false}) {
      final p = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final o in pts.skip(1)) {
        p.lineTo(o.dx, o.dy);
      }
      if (close) p.close();
      return p;
    }

    switch (reaction) {
      case Reaction.helpful:
      case Reaction.inspiring:
        canvas.drawPath(
          poly(const [
            Offset(28, 13),
            Offset(31.5, 24.5),
            Offset(43, 28),
            Offset(31.5, 31.5),
            Offset(28, 43),
            Offset(24.5, 31.5),
            Offset(13, 28),
            Offset(24.5, 24.5),
          ], close: true),
          fill,
        );

      case Reaction.insightful:
        canvas.drawCircle(const Offset(25, 25), 10, stroke(3.5));
        canvas.drawLine(
          const Offset(32.5, 32.5),
          const Offset(41, 41),
          stroke(3.5),
        );
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(25, 25), radius: 6.5),
          3.5,
          1.0,
          false,
          stroke(2),
        );

      case Reaction.guided:
        canvas.drawCircle(const Offset(28, 28), 14, stroke(3));
        canvas.drawPath(
          poly(const [
            Offset(28, 17),
            Offset(33, 28),
            Offset(23, 28),
          ], close: true),
          fill,
        );
        canvas.drawPath(
          poly(const [
            Offset(28, 39),
            Offset(33, 28),
            Offset(23, 28),
          ], close: true),
          stroke(2.5),
        );

      case Reaction.celebrate: // Got in: the graduation cap
        canvas.drawPath(
          poly(const [
            Offset(28, 15),
            Offset(44, 23),
            Offset(28, 31),
            Offset(12, 23),
          ], close: true),
          fill,
        );
        canvas.drawPath(
          Path()
            ..moveTo(20, 28)
            ..lineTo(20, 35)
            ..quadraticBezierTo(28, 41, 36, 35)
            ..lineTo(36, 28),
          stroke(3),
        );
        canvas.drawLine(
          const Offset(44, 23),
          const Offset(44, 34),
          stroke(2.5),
        );

      case Reaction.support: // Backed: a shield with a tick
        canvas.drawPath(
          Path()
            ..moveTo(28, 13)
            ..lineTo(41, 18)
            ..lineTo(41, 28)
            ..cubicTo(41, 36, 35, 41, 28, 44)
            ..cubicTo(21, 41, 15, 36, 15, 28)
            ..lineTo(15, 18)
            ..close(),
          stroke(3),
        );
        canvas.drawPath(
          poly(const [Offset(21, 28), Offset(26.5, 33.5), Offset(35, 23)]),
          stroke(3),
        );

      case Reaction.sameHere: // Been there: two overlapping circles
        canvas.drawCircle(const Offset(22, 28), 11, stroke(3));
        canvas.drawCircle(const Offset(34, 28), 11, stroke(3));

      case Reaction.loved: // a heart inside the lens
        canvas.drawCircle(const Offset(25, 25), 12, stroke(3.5));
        canvas.drawLine(
          const Offset(33.5, 33.5),
          const Offset(42, 42),
          stroke(3.5),
        );
        canvas.save();
        canvas.translate(25, 25);
        canvas.scale(0.85);
        canvas.drawPath(
          Path()
            ..moveTo(0, 8)
            ..cubicTo(-9, 2, -8, -6, -3.5, -6)
            ..cubicTo(-1.5, -6, 0, -4.5, 0, -3)
            ..cubicTo(0, -4.5, 1.5, -6, 3.5, -6)
            ..cubicTo(8, -6, 9, 2, 0, 8)
            ..close(),
          fill,
        );
        canvas.restore();

      case Reaction.honest: // a sealed badge with a tick
        const dashes = 16;
        const sweep = 3.5 / 17;
        for (var i = 0; i < dashes; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: const Offset(28, 28), radius: 17),
            i * (2 * math.pi / dashes),
            sweep,
            false,
            stroke(2.5),
          );
        }
        canvas.drawCircle(const Offset(28, 28), 12, fill);
        canvas.drawPath(
          poly(const [Offset(22, 28), Offset(26.5, 32.5), Offset(34, 24)]),
          stroke(3)..color = const Color(0xFFEAF3DE),
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ReactionPainter old) => old.reaction != reaction;
}

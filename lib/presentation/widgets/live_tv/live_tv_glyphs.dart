import 'package:flutter/material.dart';

/// The small marks of the Live TV design that no icon font has.
enum LiveTvGlyph {
  /// A solid lens with a short dim handle.
  search,

  /// A triangle up and a triangle down, each with a short dim stem.
  sort,

  /// A TV set with a star.
  tvStar,

  /// A TV set with a play triangle.
  tvPlay,

  /// A short dash and a solid arrow head.
  go,
}

/// Draws [glyph] in white in a square of [size].
class LiveTvIcon extends StatelessWidget {
  const LiveTvIcon(this.glyph, {this.size = 24, super.key});

  final LiveTvGlyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph));
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph);

  final LiveTvGlyph glyph;

  @override
  void paint(Canvas canvas, Size size) {
    // Every glyph is drawn on a 24 by 24 grid.
    canvas.scale(size.width / 24);
    final solid = Paint()..color = Colors.white;
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dim = Paint()
      ..color = Colors.white54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    // Filled, with rounded corners from a stroke of the same colour.
    void shape(List<Offset> points, {double rounding = 2}) {
      final path = Path()..addPolygon(points, true);
      canvas
        ..drawPath(path, solid)
        ..drawPath(
          path,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = rounding
            ..strokeJoin = StrokeJoin.round,
        );
    }

    void tv() {
      canvas
        ..drawRRect(
          RRect.fromLTRBR(2, 3.5, 22, 17.5, const Radius.circular(2.5)),
          line,
        )
        ..drawLine(const Offset(8, 21), const Offset(16, 21), line);
    }

    switch (glyph) {
      case LiveTvGlyph.search:
        canvas
          ..drawLine(const Offset(19, 19), const Offset(21, 21), dim)
          ..drawCircle(const Offset(11, 11), 8.5, solid);
      case LiveTvGlyph.sort:
        canvas
          ..drawLine(const Offset(7, 14.5), const Offset(7, 18.5), dim)
          ..drawLine(const Offset(17, 5.5), const Offset(17, 9.5), dim);
        shape(const [Offset(7, 5), Offset(10.5, 10.5), Offset(3.5, 10.5)]);
        shape(const [Offset(17, 19), Offset(20.5, 13.5), Offset(13.5, 13.5)]);
      case LiveTvGlyph.tvStar:
        tv();
        canvas.drawPath(
          Path()..addPolygon(const [
            Offset(12, 6.7),
            Offset(13.1, 9.2),
            Offset(15.8, 9.4),
            Offset(13.8, 11.2),
            Offset(14.4, 13.9),
            Offset(12, 12.5),
            Offset(9.6, 13.9),
            Offset(10.2, 11.2),
            Offset(8.2, 9.4),
            Offset(10.9, 9.2),
          ], true),
          line..strokeWidth = 1.3,
        );
      case LiveTvGlyph.tvPlay:
        tv();
        canvas.drawPath(
          Path()..addPolygon(const [
            Offset(10, 7.6),
            Offset(15, 10.5),
            Offset(10, 13.4),
          ], true),
          line..strokeWidth = 1.5,
        );
      case LiveTvGlyph.go:
        canvas.drawLine(
          const Offset(4.5, 12),
          const Offset(8.5, 12),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
        shape(const [Offset(13, 7.5), Offset(19, 12), Offset(13, 16.5)]);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) => glyph != oldDelegate.glyph;
}

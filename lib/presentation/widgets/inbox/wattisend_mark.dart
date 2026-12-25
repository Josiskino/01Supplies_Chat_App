import 'package:flutter/material.dart';

/// The W of Wattisend, drawn from its brand file.
class WattisendMark extends StatelessWidget {
  const WattisendMark({super.key, required this.width, required this.color});

  static const brand = Color(0xFF3547BF);

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * _bounds.height / _bounds.width),
    painter: _MarkPainter(color),
  );
}

const _bounds = Rect.fromLTRB(5, 11, 121, 94);

final _mark = Path()
  ..moveTo(6.991, 28.711)
  ..quadraticBezierTo(5, 22, 12, 22)
  ..lineTo(18.4, 22)
  ..quadraticBezierTo(23, 22, 24.921, 26.18)
  ..lineTo(38.831, 56.456)
  ..quadraticBezierTo(40, 59, 41.088, 56.42)
  ..lineTo(51.751, 31.146)
  ..quadraticBezierTo(53.5, 27, 58, 27)
  ..lineTo(62, 27)
  ..quadraticBezierTo(66.5, 27, 68.304, 31.123)
  ..lineTo(79.378, 56.435)
  ..quadraticBezierTo(80.5, 59, 81.64, 56.443)
  ..lineTo(95.126, 26.201)
  ..quadraticBezierTo(97, 22, 101.6, 22)
  ..lineTo(105.8, 22)
  ..quadraticBezierTo(107.5, 22, 108.818, 20.926)
  ..lineTo(118.674, 12.895)
  ..quadraticBezierTo(121, 11, 120.447, 13.949)
  ..lineTo(118.461, 24.543)
  ..quadraticBezierTo(118, 27, 117.03, 29.304)
  ..lineTo(96.096, 79.023)
  ..quadraticBezierTo(94, 84, 88.6, 84)
  ..lineTo(80.1, 84)
  ..quadraticBezierTo(75, 84, 72.89, 79.357)
  ..lineTo(61.241, 53.731)
  ..quadraticBezierTo(60, 51, 58.828, 53.762)
  ..lineTo(47.914, 79.489)
  ..quadraticBezierTo(46, 84, 41.1, 84)
  ..lineTo(36, 84)
  ..quadraticBezierTo(34, 84, 32.393, 85.19)
  ..lineTo(23.152, 92.036)
  ..quadraticBezierTo(20.5, 94, 21.002, 90.738)
  ..lineTo(22.226, 82.779)
  ..quadraticBezierTo(22.5, 81, 21.988, 79.274)
  ..close();

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / _bounds.width)
      ..translate(-_bounds.left, -_bounds.top)
      ..drawPath(_mark, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

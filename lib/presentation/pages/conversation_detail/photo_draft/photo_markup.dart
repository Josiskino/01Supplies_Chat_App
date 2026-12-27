import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'photo_export.dart';

enum PhotoTool { pen, line, rectangle, oval, text }

/// Positions and stroke widths are relative to the image, so the editor and
/// the exported photo use the same layout at different resolutions.
sealed class PhotoMark {
  const PhotoMark();

  void paint(Canvas canvas, Size size);
}

class PhotoStroke extends PhotoMark {
  const PhotoStroke({
    required this.tool,
    required this.color,
    required this.width,
    required this.points,
  });

  final PhotoTool tool;
  final Color color;
  final double width;
  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    Offset scale(Offset point) =>
        Offset(point.dx * size.width, point.dy * size.height);

    final start = scale(points.first);
    final end = scale(points.last);
    final paint = Paint()
      ..color = color
      ..strokeWidth = width * size.shortestSide
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    switch (tool) {
      case PhotoTool.pen:
        if (points.length == 1) {
          canvas.drawCircle(
            start,
            paint.strokeWidth / 2,
            paint..style = PaintingStyle.fill,
          );
          return;
        }
        final path = Path()..moveTo(start.dx, start.dy);
        for (final point in points.skip(1).map(scale)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      case PhotoTool.line:
        canvas.drawLine(start, end, paint);
      case PhotoTool.rectangle:
        canvas.drawRect(Rect.fromPoints(start, end), paint);
      case PhotoTool.oval:
        canvas.drawOval(Rect.fromPoints(start, end), paint);
      case PhotoTool.text:
        break;
    }
  }
}

class PhotoText extends PhotoMark {
  const PhotoText({
    required this.text,
    required this.bounds,
    required this.color,
    required this.direction,
  });

  final String text;
  final Rect bounds;
  final Color color;
  final TextDirection direction;

  Rect layoutOn(Size size) => Rect.fromLTWH(
    bounds.left * size.width,
    bounds.top * size.height,
    bounds.width * size.width,
    bounds.height * size.height,
  );

  TextStyle styleFor(Size size) => TextStyle(
    color: color,
    height: 1.18,
    fontSize: size.shortestSide * 0.075,
    fontWeight: FontWeight.w600,
    shadows: [
      Shadow(
        color: color.computeLuminance() > 0.5 ? Colors.black87 : Colors.white70,
        blurRadius: size.shortestSide * 0.008,
      ),
    ],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final box = layoutOn(size);
    final style = styleFor(size);
    final painter = TextPainter(textDirection: direction);
    double fontSize = style.fontSize!;
    for (var attempt = 0; attempt < 8; attempt++) {
      painter
        ..text = TextSpan(
          text: text,
          style: style.copyWith(fontSize: fontSize),
        )
        ..layout(maxWidth: box.width);
      if (painter.height <= box.height && painter.width <= box.width) break;
      fontSize *= 0.8;
    }
    canvas.save();
    canvas.clipRect(box);
    painter.paint(canvas, box.topLeft);
    canvas.restore();
    painter.dispose();
  }
}

class PhotoMarkupPainter extends CustomPainter {
  const PhotoMarkupPainter(this.marks);

  final List<PhotoMark> marks;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final mark in marks) {
      mark.paint(canvas, size);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PhotoMarkupPainter oldDelegate) =>
      marks != oldDelegate.marks;
}

/// Decode only as many pixels as the editor or the exported photo needs.
Future<ui.Image> loadDraftImage(String path, {int maxSide = 1536}) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final longerSide = Size(
        descriptor.width.toDouble(),
        descriptor.height.toDouble(),
      ).longestSide;
      final double scale = (maxSide / longerSide).clamp(0, 1);
      final codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * scale).round().clamp(1, maxSide),
        targetHeight: (descriptor.height * scale).round().clamp(1, maxSide),
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

Future<String> saveMarkedPhoto(
  String source,
  List<PhotoMark> marks,
  Directory directory,
  int index, {
  bool dataSaver = false,
}) async {
  final image = await loadDraftImage(source, maxSide: dataSaver ? 1280 : 1536);
  try {
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (dataSaver) canvas.drawColor(Colors.white, BlendMode.src);
    canvas.drawImage(image, Offset.zero, Paint());
    PhotoMarkupPainter(marks).paint(canvas, size);
    final picture = recorder.endRecording();
    try {
      final edited = await picture.toImage(image.width, image.height);
      try {
        if (dataSaver) {
          final bytes = await encodePhoto(edited);
          // Never increase the payload just to convert a small file to JPEG.
          if (marks.isEmpty && bytes.length >= await File(source).length()) {
            return source;
          }
          final output = File(
            '${directory.path}${Platform.pathSeparator}photo-${index + 1}.jpg',
          );
          await output.writeAsBytes(bytes);
          return output.path;
        }
        final bytes = await edited.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('Could not encode edited photo.');
        final output = File(
          '${directory.path}${Platform.pathSeparator}photo-${index + 1}.png',
        );
        await output.writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        return output.path;
      } finally {
        edited.dispose();
      }
    } finally {
      picture.dispose();
    }
  } finally {
    image.dispose();
  }
}

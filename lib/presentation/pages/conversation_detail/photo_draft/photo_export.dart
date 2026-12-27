import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;

typedef _Pixels = ({int width, int height, Uint8List rgba, bool scan});

/// Decoding happens through Flutter (including platform codecs like HEIC).
/// The CPU-heavy scan and JPEG encoders run away from the UI isolate.
Future<Uint8List> encodePhoto(ui.Image source, {bool scan = false}) async {
  final pixels = await source.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  if (pixels == null) throw StateError('Could not read photo pixels');
  return compute(_encode, (
    width: source.width,
    height: source.height,
    rgba: Uint8List.sublistView(pixels),
    scan: scan,
  ));
}

Uint8List _encode(_Pixels pixels) {
  final source = image.Image.fromBytes(
    width: pixels.width,
    height: pixels.height,
    bytes: pixels.rgba.buffer,
    bytesOffset: pixels.rgba.offsetInBytes,
    numChannels: 4,
  );
  if (pixels.scan) {
    image.grayscale(source);
    image.contrast(source, contrast: 122);
  }
  return image.encodeJpg(source, quality: pixels.scan ? 89 : 78);
}

/// Keep the receipt's aspect ratio, including for wide invoices.
Future<File> createScanPdf(ui.Image source, Directory output) async {
  final photo = pdf.MemoryImage(await encodePhoto(source, scan: true));
  final page = source.width > source.height
      ? PdfPageFormat.a4.landscape
      : PdfPageFormat.a4;
  final document = pdf.Document();
  document.addPage(
    pdf.Page(
      pageFormat: page,
      margin: const pdf.EdgeInsets.all(12),
      build: (_) =>
          pdf.Center(child: pdf.Image(photo, fit: pdf.BoxFit.contain)),
    ),
  );
  return File(
    '${output.path}${Platform.pathSeparator}scan.pdf',
  ).writeAsBytes(await document.save());
}

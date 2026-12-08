import 'dart:io' show Directory, File;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:share_plus/share_plus.dart';

/// Width, in pixels, of a shared card picture.
const double kShareImageWidth = 1080;

/// Draws the widget behind [boundaryKey] (a [RepaintBoundary]) to a PNG,
/// [kShareImageWidth] pixels wide. Anything it doesn't paint stays transparent.
Future<Uint8List?> captureShareCardPng(GlobalKey boundaryKey) async {
  final render = boundaryKey.currentContext?.findRenderObject();
  if (render is! RenderRepaintBoundary) return null;
  final ui.Image image = await render.toImage(
    pixelRatio: kShareImageWidth / render.size.width,
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes?.buffer.asUint8List();
}

/// Sends a finished card image out. Replaceable so tests don't open the real
/// system share sheet.
typedef ShareImageFn =
    Future<void> Function({
      required Uint8List png,
      required String caption,
      Rect? origin,
    });

Future<void> shareCardImageWithSystem({
  required Uint8List png,
  required String caption,
  Rect? origin,
}) async {
  // On a phone the image is written to a real temporary file first and that
  // file is shared: Android's share sheet needs a file it can open, and an
  // in-memory image is the less reliable route. The web has no file system,
  // so it shares the bytes directly.
  final XFile file;
  if (kIsWeb) {
    file = XFile.fromData(png, mimeType: 'image/png');
  } else {
    final dir = await Directory.systemTemp.createTemp('uniscope_share');
    final saved = File('${dir.path}/uniscope-share.png');
    await saved.writeAsBytes(png, flush: true);
    file = XFile(saved.path, mimeType: 'image/png');
  }
  await SharePlus.instance.share(
    ShareParams(
      files: [file],
      fileNameOverrides: const ['uniscope-share.png'],
      text: caption,
      sharePositionOrigin: origin,
    ),
  );
}

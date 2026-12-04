// Renders the app icon and splash images from NotifymeLogoPainter, so they
// always match the in-app logo. Run after changing the logo:
//
//   flutter test tool/brand_assets_test.dart
//
// Pass --dart-define=PREVIEW_DIR=/some/dir to also write a large preview.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notifyme/widgets/logo.dart';

const _res = 'android/app/src/main/res';

/// Android density buckets and their scale vs mdpi.
const _densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

Future<void> _render(String path, int px, LogoStyle style) async {
  final recorder = ui.PictureRecorder();
  NotifymeLogoPainter(style: style).paint(Canvas(recorder), Size.square(px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  testWidgets('render brand assets', (tester) async {
    await tester.runAsync(() async {
      const preview = String.fromEnvironment('PREVIEW_DIR');
      if (preview.isNotEmpty) {
        await _render('$preview/logo_tile.png', 512, LogoStyle.tile);
        await _render('$preview/logo_foreground.png', 512, LogoStyle.foreground);
        await _render('$preview/logo_monochrome.png', 512, LogoStyle.monochrome);
        return;
      }

      for (final MapEntry(key: bucket, value: scale) in _densities.entries) {
        // Legacy launcher icon (pre-Android 8): 48dp tile.
        await _render('$_res/mipmap-$bucket/ic_launcher.png', (48 * scale).round(), LogoStyle.tile);
        // Adaptive icon layers (Android 8+): 108dp.
        await _render('$_res/mipmap-$bucket/ic_launcher_foreground.png', (108 * scale).round(), LogoStyle.foreground);
        await _render('$_res/mipmap-$bucket/ic_launcher_monochrome.png', (108 * scale).round(), LogoStyle.monochrome);
        // Launch screen logo (pre-Android 12): 112dp tile.
        await _render('$_res/drawable-$bucket/splash_logo.png', (112 * scale).round(), LogoStyle.tile);
        // Status-bar notification icon: 24dp white silhouette.
        await _render('$_res/drawable-$bucket/ic_notification.png', (24 * scale).round(), LogoStyle.notification);
        // Android 12+ splash icon: 288dp, artwork inside the centre circle.
        await _render('$_res/drawable-$bucket/splash_icon.png', (288 * scale).round(), LogoStyle.foreground);
      }
    });
  });
}

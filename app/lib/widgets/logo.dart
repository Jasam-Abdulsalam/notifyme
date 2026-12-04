import 'package:flutter/material.dart';

/// notifyme's mark: a notification bell whose body is a cinema ticket (side
/// notches and a perforated tear line). "Tickets" + "alert" in one symbol.
///
/// The brand is deliberately movie-neutral; movie looks live in MovieTheme.
/// Drawn in code, so the in-app logo, splash and app icon are always the same
/// shape (the icon PNGs are rendered from this by tool/brand_assets_test.dart).
enum LogoStyle {
  /// Rounded tile with background: in-app logo, legacy launcher icon, splash.
  tile,

  /// No background, artwork kept inside the adaptive-icon safe zone.
  foreground,

  /// Single-colour silhouette for Android 13+ themed icons.
  monochrome,

  /// Same silhouette filling the canvas: status-bar notification icon.
  notification,
}

/// The app's own colours (cinema red on black), used for the icon, splash
/// and brand header, whatever movie is being watched.
abstract final class BrandColors {
  static const background = Color(0xFF0B0B0D);
  static const red = Color(0xFFE5323B);
  static const redDeep = Color(0xFF9E1219);
  static const text = Color(0xFFF4F1EC);
  static const muted = Color(0xFF8E8A86);
}

class NotifymeLogo extends StatelessWidget {
  const NotifymeLogo({super.key, this.size = 40, this.style = LogoStyle.tile, this.swing = 0});
  final double size;
  final LogoStyle style;

  /// Bell tilt in radians, for the splash's little ring.
  final double swing;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: NotifymeLogoPainter(style: style, swing: swing));
}

class NotifymeLogoPainter extends CustomPainter {
  const NotifymeLogoPainter({this.style = LogoStyle.tile, this.swing = 0});
  final LogoStyle style;
  final double swing;

  /// The bell-ticket silhouette on a unit square, with notches and
  /// perforation cut out (so they're see-through in every style).
  static Path bellPath() {
    final bell = Path()
      ..moveTo(0.20, 0.735)
      ..cubicTo(0.255, 0.69, 0.275, 0.62, 0.275, 0.50)
      ..cubicTo(0.275, 0.33, 0.37, 0.215, 0.50, 0.215)
      ..cubicTo(0.63, 0.215, 0.725, 0.33, 0.725, 0.50)
      ..cubicTo(0.725, 0.62, 0.745, 0.69, 0.80, 0.735)
      ..close()
      // Rim.
      ..addRRect(RRect.fromLTRBR(0.16, 0.715, 0.84, 0.785, const Radius.circular(0.035)))
      // Knob on top.
      ..addOval(Rect.fromCircle(center: const Offset(0.5, 0.19), radius: 0.045));

    // Ticket: semicircle notches on both sides of the tear line…
    const tearY = 0.555;
    final cuts = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0.272, tearY), radius: 0.062))
      ..addOval(Rect.fromCircle(center: const Offset(0.728, tearY), radius: 0.062));
    // …and the perforation between them.
    for (var x = 0.36; x < 0.62; x += 0.07) {
      cuts.addRRect(RRect.fromLTRBR(x, tearY - 0.013, x + 0.042, tearY + 0.013, const Radius.circular(0.013)));
    }
    final body = Path.combine(PathOperation.union, bell, Path());
    final ticketBell = Path.combine(PathOperation.difference, body, cuts);

    // Clapper.
    return ticketBell..addOval(Rect.fromCircle(center: const Offset(0.5, 0.845), radius: 0.055));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);

    final tile = RRect.fromRectAndRadius(Offset.zero & Size.square(s), Radius.circular(s * 0.23));
    if (style == LogoStyle.tile) {
      canvas.clipRRect(tile);
      canvas.drawRRect(tile, Paint()..color = BrandColors.background);
      // Faint red glow behind the bell.
      canvas.drawRect(
        Offset.zero & Size.square(s),
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.05),
            radius: 0.6,
            colors: [BrandColors.red.withValues(alpha: 0.28), BrandColors.red.withValues(alpha: 0)],
          ).createShader(Offset.zero & Size.square(s)),
      );
    }

    // Fit the unit-square design: full size for the tile and status-bar
    // icon, shrunk into the safe zone for adaptive icon layers.
    final inset = switch (style) {
      LogoStyle.tile => 0.06,
      LogoStyle.notification => 0.0,
      LogoStyle.foreground || LogoStyle.monochrome => 0.20,
    };
    final scale = s * (1 - 2 * inset);
    canvas.translate(s * inset, s * inset);

    // Swing around the knob, like a ringing bell.
    if (swing != 0) {
      canvas.translate(0.5 * scale, 0.19 * scale);
      canvas.rotate(swing);
      canvas.translate(-0.5 * scale, -0.19 * scale);
    }
    canvas.scale(scale);

    final bell = bellPath();
    if (style == LogoStyle.monochrome || style == LogoStyle.notification) {
      canvas.drawPath(bell, Paint()..color = Colors.white);
    } else {
      canvas.drawPath(
        bell,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [BrandColors.red, BrandColors.redDeep],
          ).createShader(const Rect.fromLTWH(0.15, 0.15, 0.7, 0.75)),
      );
      // Soft highlight down the bell's left shoulder.
      canvas.drawPath(
        Path()
          ..moveTo(0.33, 0.47)
          ..cubicTo(0.33, 0.36, 0.39, 0.285, 0.47, 0.27),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.022
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.28),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(NotifymeLogoPainter old) => old.style != style || old.swing != swing;
}

/// The brand name: "notify" + "me" in brand red, in bold, tight Manrope.
/// Modern and movie-neutral on purpose (Cinzel is a movie display font).
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 24, this.color = BrandColors.text});
  final double size;

  /// Colour of "notify"; "me" is always brand red.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: 'Manrope',
      fontSize: size,
      fontVariations: const [FontVariation('wght', 800)],
      letterSpacing: -0.04 * size,
      height: 1,
      color: color,
    );
    return Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'notify'),
        TextSpan(text: 'me', style: style.copyWith(color: BrandColors.red)),
      ]),
      style: style,
    );
  }
}

import 'package:flutter/material.dart';

/// Minimum contrast of the banner text (white) against every gradient stop.
const bannerMinContrast = 4.5;

double _contrastWithWhite(Color c) => 1.05 / (c.computeLuminance() + .05);

/// A smooth 3-stop gradient derived from one banner [base] colour, so a banner
/// needs no extra colour data: a warmer, lighter start, the base, and a deeper,
/// cooler end. Every stop is darkened as far as needed to keep white text at
/// least [bannerMinContrast]:1 legible.
List<Color> bannerGradientStops(Color base) {
  final hsl = HSLColor.fromColor(base);
  Color stop(double hueShift, double lightnessShift) {
    var l = (hsl.lightness + lightnessShift).clamp(0.04, 0.9);
    final hue = (hsl.hue + hueShift) % 360;
    var color = hsl.withHue(hue < 0 ? hue + 360 : hue).withLightness(l).toColor();
    while (_contrastWithWhite(color) < bannerMinContrast && l > 0.04) {
      l -= .01;
      color = hsl.withHue(hue < 0 ? hue + 360 : hue).withLightness(l).toColor();
    }
    return color;
  }

  // The middle is the base itself when it already reads well with white text,
  // else its darkened form.
  final middle = _contrastWithWhite(base) >= bannerMinContrast
      ? base
      : stop(0, 0);
  return [stop(14, .11), middle, stop(-12, -.08)];
}

/// The banner's background gradient.
LinearGradient bannerGradient(Color base) => LinearGradient(
  begin: AlignmentDirectional.topStart,
  end: AlignmentDirectional.bottomEnd,
  colors: bannerGradientStops(base),
);

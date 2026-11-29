import 'package:flutter/material.dart';

/// The GameAll logo for a page's mode: the dark logo on a light page, the light (white) logo on a dark page, so it is always
/// readable. (The splash plays on a dark video and keeps the white logo.)
const brandLogoForLightMode = 'assets/images/gameall_logo_light.png'; // dark lettering, for light pages
const brandLogoForDarkMode = 'assets/images/gameall_logo_white.png'; // white lettering, for dark pages

String brandLogoAsset(Brightness brightness) => brightness == Brightness.dark ? brandLogoForDarkMode : brandLogoForLightMode;

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.height, this.alignment = Alignment.center, this.fit, this.cacheHeight, this.filterQuality = FilterQuality.low});

  final double height;
  final Alignment alignment;
  final BoxFit? fit;
  final int? cacheHeight;
  final FilterQuality filterQuality;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      brandLogoAsset(Theme.of(context).brightness),
      height: height,
      alignment: alignment,
      fit: fit,
      cacheHeight: cacheHeight,
      filterQuality: filterQuality,
    );
  }
}

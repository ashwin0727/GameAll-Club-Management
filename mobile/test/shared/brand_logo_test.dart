import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gameall_club_mobile/shared/widgets/brand_logo.dart';

String _shownAsset(WidgetTester tester) {
  final image = tester.widget<Image>(find.byType(Image));
  return ((image.image as AssetImage).assetName);
}

void main() {
  test('light page gets the dark logo, dark page gets the white logo', () {
    expect(brandLogoAsset(Brightness.light), 'assets/images/gameall_logo_light.png');
    expect(brandLogoAsset(Brightness.dark), 'assets/images/gameall_logo_white.png');
  });

  testWidgets('BrandLogo follows the theme it is shown in', (tester) async {
    Future<void> pump(Brightness b) => tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: b),
            home: const Scaffold(body: BrandLogo(height: 30)),
          ),
        );

    await pump(Brightness.light);
    expect(_shownAsset(tester), 'assets/images/gameall_logo_light.png');

    await pump(Brightness.dark);
    await tester.pumpAndSettle(); // the theme change animates
    expect(_shownAsset(tester), 'assets/images/gameall_logo_white.png');
  });
}

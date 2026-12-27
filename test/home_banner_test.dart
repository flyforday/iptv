import 'package:another_iptv_player/ui/widgets/hero_banner.dart';
import 'package:another_iptv_player/utils/app_themes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<double> bannerHeight(
    WidgetTester tester,
    Size size, {
    String title = 'Fracture américaine',
    double textScale = 1,
    double topInset = 80,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.darkTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                HeroBanner(
                  title: title,
                  posterUrl: null,
                  tagline: 'Documentaire  •  2026',
                  topInset: topInset,
                  onPlay: () {},
                  onInfo: () {},
                  onToggleList: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // Le titre ne passe jamais sous la barre du haut.
    expect(
      tester.getTopLeft(find.text(title).last).dy,
      greaterThanOrEqualTo(topInset),
    );
    return tester.getSize(find.byType(HeroBanner)).height;
  }

  for (final size in const [
    Size(320, 568),
    Size(360, 740),
    Size(393, 852),
    Size(820, 1180),
    Size(1180, 820),
    Size(1366, 768),
    Size(1920, 1050),
  ]) {
    testWidgets('bannière basse en ${size.width}x${size.height}', (t) async {
      final height = await bannerHeight(t, size);
      expect(height, lessThanOrEqualTo(360));
      expect(height / size.height, lessThan(0.54));
    });
  }

  testWidgets('titre long et grands caractères : rien ne déborde', (t) async {
    const title =
        'Un très long titre de documentaire qui tient sur deux lignes';
    for (final size in const [Size(320, 568), Size(800, 360)]) {
      await bannerHeight(t, size, title: title, textScale: 1.6);
    }
  });
}

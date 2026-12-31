import 'package:another_iptv_player/l10n/app_localizations.dart';
import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/services/app_state.dart';
import 'package:another_iptv_player/services/network_watch.dart';
import 'package:another_iptv_player/ui/widgets/escape_to_leave.dart';
import 'package:another_iptv_player/widgets/playlist_info_widget.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<NavigatorState> openVideo(
    WidgetTester tester,
    TargetPlatform p,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: p),
        home: const Text('accueil'),
      ),
    );
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const EscapeToLeave(child: Text('vidéo')),
      ),
    );
    await tester.pumpAndSettle();
    return nav;
  }

  testWidgets('PC : Échap ferme d’abord ce qui est au-dessus, puis la vidéo', (
    tester,
  ) async {
    final nav = await openVideo(tester, TargetPlatform.windows);
    nav.push(
      MaterialPageRoute<void>(builder: (_) => const Text('plein écran')),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('plein écran'), findsOneWidget);

    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('vidéo'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('accueil'), findsOneWidget);
  });

  testWidgets('Android : Échap ne change rien', (tester) async {
    await openVideo(tester, TargetPlatform.android);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('vidéo'), findsOneWidget);
  });

  testWidgets('réglages : serveur, identifiant et mot de passe masqués', (
    tester,
  ) async {
    final playlist = Playlist(
      id: 'p',
      name: 'Essai',
      type: PlaylistType.xtream,
      url: 'http://exemple.invalid',
      username: 'personne',
      password: 'fictif',
      createdAt: DateTime(2026),
    );
    AppState.currentPlaylist = playlist;
    addTearDown(() => AppState.currentPlaylist = null);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlaylistInfoWidget(playlist: playlist),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final secret in ['http://exemple.invalid', 'personne', 'fictif']) {
      expect(find.text(secret), findsNothing);
    }
    await tester.tap(find.text('Afficher mes codes'));
    await tester.pumpAndSettle();
    for (final secret in ['http://exemple.invalid', 'personne', 'fictif']) {
      expect(find.text(secret), findsOneWidget);
    }
  });

  test('un VPN compte comme une connexion', () {
    expect(isOnline([ConnectivityResult.vpn]), isTrue);
    expect(isOnline([ConnectivityResult.none]), isFalse);
  });
}

import 'package:another_iptv_player/database/database.dart';
import 'package:another_iptv_player/models/api_configuration_model.dart';
import 'package:another_iptv_player/models/playlist_model.dart';
import 'package:another_iptv_player/l10n/app_localizations.dart';
import 'package:another_iptv_player/repositories/iptv_repository.dart';
import 'package:another_iptv_player/screens/xtream-codes/xtream_code_data_loader_screen.dart';
import 'package:another_iptv_player/services/service_locator.dart';
import 'package:another_iptv_player/utils/connection_problem.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Codes fictifs, reconnaissables s'ils apparaissaient dans un message.
final _config = ApiConfig(
  baseUrl: 'http://exemple.invalid',
  username: 'personne',
  password: 'fictif',
);

Future<(bool, String?)> _connect(MockClientHandler answer) =>
    http.runWithClient(() async {
      final repo = IptvRepository(_config, 'p');
      final info = await repo.getPlayerInfo(forceRefresh: true);
      return (info != null, repo.connectionProblem);
    }, () => MockClient(answer));

void main() {
  late AppDatabase db;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    getIt.registerSingleton<AppDatabase>(db);
  });
  tearDown(() async {
    await getIt.reset();
    await db.close();
  });

  final cases = <String, (String, int, String?)>{
    'compte actif': ('{"user_info":{"auth":1,"status":"Active"}}', 200, null),
    'serveur sans champ auth': ('{"user_info":{"status":"Active"}}', 200, null),
    'mauvais codes': (
      '{"user_info":{"auth":0}}',
      200,
      ConnectionProblem.badCodes,
    ),
    'mauvais codes, réponse 401': ('', 401, ConnectionProblem.badCodes),
    'abonnement terminé': (
      '{"user_info":{"auth":1,"status":"Expired"}}',
      200,
      ConnectionProblem.expired,
    ),
    'compte bloqué': (
      '{"user_info":{"auth":"1","status":"Banned"}}',
      200,
      ConnectionProblem.disabled,
    ),
    'autre site': ('<html></html>', 200, ConnectionProblem.notIptv),
    'réponse vide': ('[]', 200, ConnectionProblem.notIptv),
  };
  cases.forEach((name, c) {
    test(name, () async {
      final (ok, problem) = await _connect(
        (_) async => http.Response(c.$1, c.$2),
      );
      expect(problem, c.$3);
      expect(ok, c.$3 == null);
    });
  });

  test('serveur en panne : le code est donné', () async {
    final (ok, problem) = await _connect((_) async => http.Response('', 502));
    expect(ok, isFalse);
    expect(problem, contains('502'));
  });

  test('sans réseau, le message ne montre ni l’adresse ni les codes', () async {
    final (ok, problem) = await _connect(
      (r) async => throw http.ClientException('échec', r.url),
    );
    expect(ok, isFalse);
    expect(problem, ConnectionProblem.unreachable);
  });

  testWidgets(
    'erreur au chargement : message et bouton visibles sur petit écran',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              locale: const Locale('fr'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: XtreamCodeDataLoaderScreen(
                refreshAll: true,
                playlist: Playlist(
                  id: 'p',
                  name: 'Essai',
                  type: PlaylistType.xtream,
                  url: _config.baseUrl,
                  username: _config.username,
                  password: _config.password,
                  createdAt: DateTime(2026),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        },
        () => MockClient(
          (_) async =>
              http.Response('{"user_info":{"auth":1,"status":"Expired"}}', 200),
        ),
      );
      expect(find.text(ConnectionProblem.expired), findsOneWidget);
      expect(find.text('Fermer').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Signale les coupures et les retours du réseau (vrai : connecté).
///
/// Sur Windows, l'écoute native de connectivity_plus n'est pas utilisée : elle
/// déréférence un pointeur nul quand le service réseau de Windows est
/// indisponible, ce qui ferme l'app d'un coup. On regarde à la place, toutes
/// les 5 secondes, si le PC a une adresse réseau.
Stream<bool> networkChanges() {
  if (Platform.isWindows) {
    return Stream<void>.periodic(
      const Duration(seconds: 5),
    ).asyncMap((_) => _hasAddress()).distinct();
  }
  var first = true;
  return Connectivity().onConnectivityChanged.asyncMap((results) async {
    // Le premier événement peut dater d'avant l'ouverture de la vidéo.
    if (first) {
      first = false;
      results = await Connectivity().checkConnectivity();
    }
    return isOnline(results);
  });
}

/// Tout type de réseau compte, VPN compris.
bool isOnline(List<ConnectivityResult> results) =>
    results.any((r) => r != ConnectivityResult.none);

Future<bool> _hasAddress() async {
  try {
    return (await NetworkInterface.list()).isNotEmpty;
  } catch (_) {
    // Dans le doute, ne pas annoncer une coupure.
    return true;
  }
}

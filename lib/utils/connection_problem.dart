import 'type_convertions.dart';

/// Pourquoi la connexion au fournisseur échoue, en mots simples.
/// Les messages ne citent jamais l'erreur brute : elle contiendrait l'adresse
/// complète, donc les codes.
class ConnectionProblem {
  static const badCodes =
      'Identifiant ou mot de passe refusé par le fournisseur. '
      'Recopie-les exactement, majuscules comprises.';
  static const expired =
      'L’abonnement IPTV est terminé. Il faut le renouveler auprès du '
      'fournisseur : l’application n’est pas en cause.';
  static const disabled =
      'L’abonnement IPTV est bloqué par le fournisseur. Contacte-le : '
      'l’application n’est pas en cause.';
  static const unreachable =
      'Le serveur ne répond pas. Vérifie la connexion internet, puis '
      'l’adresse du serveur, et réessaie.';
  static const notIptv =
      'Cette adresse répond, mais ce n’est pas un serveur IPTV. '
      'Vérifie l’adresse du serveur.';

  static String fromStatus(int code) => switch (code) {
    401 || 403 => badCodes,
    404 => notIptv,
    >= 500 =>
      'Le serveur du fournisseur est en panne (code $code). '
          'Réessaie un peu plus tard.',
    _ => 'Le fournisseur a refusé la connexion (code $code).',
  };

  /// Null si [body], la réponse de `player_api.php`, autorise l'accès.
  static String? fromBody(Object? body) {
    if (body is! Map || body['user_info'] is! Map) return notIptv;
    final user = body['user_info'] as Map;
    // Certains serveurs n'envoient pas « auth » : absent ne veut pas dire refusé.
    if (user['auth'] != null && safeInt(user['auth']) == 0) return badCodes;
    return switch (safeString(user['status']).toLowerCase()) {
      'expired' => expired,
      'banned' || 'disabled' => disabled,
      _ => null,
    };
  }
}

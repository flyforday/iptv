import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

bool _isTv = false;

/// Vrai sur une télé (Android TV, Google TV, Xiaomi TV) : l'app se pilote
/// alors à la télécommande. Toujours faux sur téléphone, PC et web.
bool get isTv => _isTv;

@visibleForTesting
set debugIsTv(bool value) => _isTv = value;

/// À appeler une fois avant d'afficher l'app. Le même APK sert aux téléphones
/// et aux télés : c'est l'appareil qui décide.
Future<void> detectTv() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    final info = await DeviceInfoPlugin().androidInfo;
    _isTv = info.systemFeatures.any(tvFeatures.contains);
  } catch (_) {
    _isTv = false;
  }
  if (_isTv) {
    // Une télé a peu de mémoire : moins d'affiches gardées en réserve.
    PaintingBinding.instance.imageCache.maximumSizeBytes = 48 << 20;
  }
}

const tvFeatures = {
  'android.software.leanback',
  'android.software.leanback_only',
  'android.hardware.type.television',
};

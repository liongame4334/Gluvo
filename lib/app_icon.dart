import 'package:flutter/services.dart';

import 'store.dart';

int get _color {
  final s = AppSettings.instance;
  return s.midnight ? s.midnightColorIndex : s.colorIndex;
}

/// Seçili renge ait simge görseli (1 = mavi, asıl simge).
String get appIconAsset =>
    _color == 1 ? 'assets/icon/AppIcon.png' : 'assets/icon/Icon$_color.png';

/// Ana ekrandaki uygulama simgesini seçili renge getirir.
Future<void> syncAppIcon() async {
  try {
    await const MethodChannel('liveactivity')
        .invokeMethod('setIcon', _color == 1 ? null : 'Icon$_color');
  } catch (_) {
    // Simge değişmezse uygulama çalışmaya devam eder.
  }
}

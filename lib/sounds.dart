import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Alarm sesleri uygulamanın içinde üretilir ve Library/Sounds klasörüne
/// yazılır; iOS bildirim seslerini oradan da okur (30 sn'den kısa olmalı).
class AlarmSounds {
  static const names = {
    'default': 'iPhone varsayılanı',
    'siren': 'Siren',
    'bip': 'Hızlı bip',
    'can': 'Çan',
    'yukselen': 'Yükselen ton',
  };

  static const _rate = 22050;

  static String? fileFor(String key) => key == 'default' ? null : 'alarm_$key.wav';

  static Future<void> install() async {
    final dir = Directory('${(await getLibraryDirectory()).path}/Sounds');
    await dir.create(recursive: true);
    for (final key in names.keys) {
      final name = fileFor(key);
      if (name == null) continue;
      final file = File('${dir.path}/$name');
      if (!await file.exists()) await file.writeAsBytes(_wav(key), flush: true);
    }
  }

  /// [t] saniyesindeki örnek (-1..1).
  static double _sample(String key, double t) {
    double tone(double hz) => math.sin(2 * math.pi * hz * t);
    switch (key) {
      case 'siren':
        return tone((t % 0.8) < 0.4 ? 880 : 1320);
      case 'bip':
        // Üç kısa bip, sonra ara.
        final p = t % 1.2;
        return p < 0.6 && (p % 0.2) < 0.12 ? tone(1760) : 0;
      case 'can':
        final p = t % 1.5;
        return math.exp(-3 * p) * (0.7 * tone(1046) + 0.3 * tone(2093));
      default:
        final p = t % 1.0;
        // Frekansı düzgün artan ton.
        return math.sin(2 * math.pi * (500 * p + 600 * p * p));
    }
  }

  static Uint8List _wav(String key) {
    const seconds = 12;
    const count = _rate * seconds;
    final data = ByteData(44 + count * 2);
    void text(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    data.setUint32(4, 36 + count * 2, Endian.little);
    text(8, 'WAVEfmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // tek kanal
    data.setUint32(24, _rate, Endian.little);
    data.setUint32(28, _rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    text(36, 'data');
    data.setUint32(40, count * 2, Endian.little);
    for (var i = 0; i < count; i++) {
      final v = _sample(key, i / _rate).clamp(-1.0, 1.0);
      data.setInt16(44 + i * 2, (v * 30000).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

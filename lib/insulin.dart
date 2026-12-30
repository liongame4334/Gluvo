import 'l10n.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'store.dart';

/// Girilen bir insülin dozu. Uygulama doz hesabı yapmaz, sadece kaydeder.
class Dose {
  static get kinds => [tr('Öğün (hızlı)'), tr('Düzeltme (hızlı)'), tr('Uzun etkili (bazal)')];

  final int timeMs;
  final double units;
  final int kind;
  bool attempted; // Nightscout'a en az bir kez gönderilmeye çalışıldı
  bool synced;
  bool deleted; // Nightscout'tan silinmeyi bekliyor
  Dose(this.timeMs, this.units, this.kind,
      {this.attempted = false, this.synced = false, this.deleted = false});

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(timeMs);

  String get label {
    final n = units == units.roundToDouble()
        ? units.round().toString()
        : units.toStringAsFixed(1).replaceAll('.', ',');
    return '$n Ü';
  }

  String get createdAt =>
      DateTime.fromMillisecondsSinceEpoch(timeMs, isUtc: true).toIso8601String();

  List<Object> toJson() => [timeMs, units, kind, attempted, synced, deleted];
  static Dose fromJson(List<dynamic> j) => Dose(
      (j[0] as num).toInt(), (j[1] as num).toDouble(), (j[2] as num).toInt(),
      attempted: j[3] as bool, synced: j[4] as bool, deleted: j[5] as bool);
}

class Insulin extends ChangeNotifier {
  Insulin._();
  static final Insulin instance = Insulin._();

  List<Dose>? _cache;
  bool _busy = false;
  String? error;

  List<Dose> get _all => _cache ??= [
        for (final j in jsonDecode(
            AppSettings.instance.prefs.getString('insulin') ?? '[]') as List)
          Dose.fromJson(j as List<dynamic>)
      ];

  /// Silinmemiş dozlar, eskiden yeniye.
  List<Dose> get doses => [
        for (final d in _all)
          if (!d.deleted) d
      ];

  Future<void> _save() async {
    await AppSettings.instance.prefs
        .setString('insulin', jsonEncode([for (final d in _all) d.toJson()]));
    notifyListeners();
  }

  Future<void> add(Dose dose) async {
    _all
      ..add(dose)
      ..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    await _save();
    await sync();
  }

  Future<void> remove(Dose dose) async {
    if (dose.attempted) {
      dose.deleted = true;
    } else {
      _all.remove(dose);
    }
    await _save();
    await sync();
  }

  /// Bekleyen ekleme ve silmeleri Nightscout'a gönderir.
  Future<void> sync() async {
    final s = AppSettings.instance;
    if (_busy || !s.nsEnabled || s.nsUrl.trim().isEmpty) return;
    _busy = true;
    try {
      while (true) {
        final pending = _all.where((d) => d.deleted || !d.synced).toList();
        if (pending.isEmpty) break;
        final d = pending.first;
        if (d.deleted) {
          await _delete(d);
          _all.remove(d);
        } else {
          d.attempted = true;
          await _save();
          await _post(d);
          d.synced = true;
        }
        error = null;
        await _save();
      }
    } catch (e) {
      error = 'Nightscout: $e';
      notifyListeners();
    } finally {
      _busy = false;
    }
  }

  Future<String> _request(String method, String path, [Object? body]) async {
    final s = AppSettings.instance;
    var url = s.nsUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.openUrl(method, Uri.parse('$url$path'));
      req.headers.set(
          'api-secret', sha1.convert(utf8.encode(s.nsSecret.trim())).toString());
      req.headers.set('accept', 'application/json');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final resp = await req.close();
      final text = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw 'HTTP ${resp.statusCode}';
      }
      return text;
    } finally {
      client.close();
    }
  }

  Future<void> _post(Dose d) async {
    // Uzun etkili dozu "Note" olarak gönder: Nightscout onu aktif insülin
    // (IOB) hesabına hızlı insülin gibi katmasın.
    final long = d.kind == 2;
    await _request('POST', '/api/v1/treatments.json', {
      'eventType': long ? 'Note' : (d.kind == 0 ? 'Meal Bolus' : 'Correction Bolus'),
      if (!long) 'insulin': d.units,
      if (long) 'notes': trf('Uzun etkili insülin: {0}', [d.label]),
      'created_at': d.createdAt,
      'enteredBy': 'Gluvo',
    });
  }

  Future<void> _delete(Dose d) async {
    // Eski adla gönderilmiş kayıtlar da silinebilsin.
    for (final by in ['Gluvo', 'Juggluco4iOS']) {
      final query = 'find%5Bcreated_at%5D=${Uri.encodeQueryComponent(d.createdAt)}'
          '&find%5BenteredBy%5D=$by';
      final found = jsonDecode(await _request('GET', '/api/v1/treatments.json?$query'));
      for (final t in found as List) {
        final id = (t as Map)['_id'];
        if (id != null && t['created_at'] == d.createdAt) {
          await _request('DELETE', '/api/v1/treatments/$id');
        }
      }
    }
  }
}

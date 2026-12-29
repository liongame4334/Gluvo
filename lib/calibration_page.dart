import 'l10n.dart';
import 'package:flutter/material.dart';

import 'calibration.dart';
import 'chart.dart';
import 'sensor_service.dart';
import 'store.dart';

class CalibrationPage extends StatelessWidget {
  const CalibrationPage({super.key});

  void _message(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _confirm(BuildContext context, String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Vazgeç'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Evet'))),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> add(BuildContext context) async {
    final settings = AppSettings.instance;
    final id = SensorService.instance.sensorId;
    final store = ReadingStore.instance;
    final latestRaw = store.latest(id);
    // Kalibrasyonsuz değer (ham ya da algoritma).
    final sensor = latestRaw == null
        ? null
        : store.base(ReadingStore.keyFor(id), latestRaw);
    if (sensor == null || DateTime.now().difference(sensor.time).inMinutes > 5) {
      _message(context, tr('Güncel sensör değeri yok. Bağlantıyı bekleyin.'));
      return;
    }
    var input = '';
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Parmaktan ölçüm')),
        content: TextField(
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => input = v,
          decoration: InputDecoration(
            suffixText: settings.unit,
            helperText: tr('Şu an yaptığınız ölçümü girin'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Vazgeç'))),
          FilledButton(onPressed: () => Navigator.pop(c, input), child: Text(tr('Devam'))),
        ],
      ),
    );
    if (text == null || !context.mounted) return;
    final number = double.tryParse(text.trim().replaceAll(',', '.'));
    final mgdl = number == null ? null : (settings.useMgdl ? number : number * 18.0182);
    if (mgdl == null || mgdl < 40 || mgdl > 400) {
      _message(context, tr('Geçersiz değer (40-400 mg/dL arası olmalı).'));
      return;
    }
    final slope = store.slope(sensor.time);
    final warnings = [
      if (slope != null && slope.abs() > 1)
        tr('Şekeriniz hızlı değişiyor; sabitken kalibre etmek daha doğru olur.'),
      if ((mgdl - sensor.mgdl).abs() > sensor.mgdl * 0.3)
        tr('Ölçüm ile sensör arasında büyük fark var. Ellerinizi yıkayıp tekrar ölçün.'),
    ];
    final ok = await _confirm(
        context,
        tr('Kaydedilsin mi?'),
        trf('Sensör (kalibrasyonsuz): {0}\n', [settings.format(sensor)]) +
            trf('Parmak: {0} {1}', [settings.formatMgdl(mgdl), settings.unit]) +
            '${warnings.isEmpty ? '' : '\n\n${warnings.join('\n')}'}');
    if (!ok) return;
    await Calibrations.instance.add(
        ReadingStore.keyFor(id), CalPoint(sensor.timeMs, sensor.mgdl, mgdl));
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final service = SensorService.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Kalibrasyon'))),
      floatingActionButton: service.hasSensor
          ? FloatingActionButton.extended(
              onPressed: () => add(context),
              icon: const Icon(Icons.add),
              label: Text(tr('Ölçüm ekle')),
            )
          : null,
      body: ListenableBuilder(
        listenable: Calibrations.instance,
        builder: (context, _) {
          final key = ReadingStore.keyFor(service.sensorId);
          final points = Calibrations.instance.of(key).reversed.toList();
          if (points.isEmpty) {
            return Center(child: Text(tr('Kalibrasyon yok')));
          }
          return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
            for (final p in points)
              ListTile(
                title: Text(
                    trf('Parmak {0}  •  Sensör {1}', [settings.formatMgdl(p.y), settings.formatMgdl(p.x)])),
                subtitle: Text(() {
                  final t = DateTime.fromMillisecondsSinceEpoch(p.timeMs);
                  return '${t.day}.${t.month}.${t.year} ${hm(t)}';
                }()),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await _confirm(context, tr('Emin misiniz?'),
                        tr('Bu kalibrasyon silinecek ve değerler yeniden hesaplanacak.'));
                    if (ok) await Calibrations.instance.remove(key, p);
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}

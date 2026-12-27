import 'dart:async';

import 'package:flutter/material.dart';

import 'sensor_service.dart';
import 'store.dart';

/// Geçici ana ekran: grafik 2. bölümde eklenecek.
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // "x dk önce" yazısı veri gelmese de güncellensin.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final service = SensorService.instance;
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([service, settings]),
      builder: (context, _) {
        final latest = service.latest;
        final rows = service.hasSensor
            ? ReadingStore.instance.recent(service.sensorId, 30)
            : <Reading>[];
        final age = latest == null
            ? null
            : DateTime.now().difference(latest.time).inMinutes;
        final old = age != null && age >= 10;
        return ListView(padding: const EdgeInsets.all(12), children: [
          Card(
            color: old ? null : Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Text(latest == null ? '---' : settings.format(latest),
                    style: const TextStyle(fontSize: 64, fontWeight: FontWeight.bold)),
                Text('${settings.unit}  •  ham değer'),
                const SizedBox(height: 4),
                Text(age == null
                    ? 'Henüz değer yok'
                    : (age < 1 ? 'şimdi' : '$age dk önce${old ? '  •  GÜNCEL DEĞİL' : ''}')),
              ]),
            ),
          ),
          for (final r in rows)
            ListTile(
              dense: true,
              leading: Text(_hm(r.time)),
              trailing: Text(settings.format(r), style: const TextStyle(fontSize: 18)),
            ),
        ]);
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'scan_page.dart';
import 'sensor_service.dart';
import 'store.dart';

class SensorPage extends StatefulWidget {
  const SensorPage({super.key});
  @override
  State<SensorPage> createState() => _SensorPageState();
}

class _SensorPageState extends State<SensorPage> {
  final service = SensorService.instance;
  final macCtl = TextEditingController(text: AppSettings.instance.mac);

  @override
  void dispose() {
    macCtl.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _disconnect() async {
    final ok = await _confirm(
        'Emin misiniz?',
        '${service.sensorName} bağlantısı kesilecek. Yeniden bağlanana kadar yeni şeker verisi gelmeyecek.',
        'Evet, kes');
    if (ok) await service.disconnectByUser();
  }

  Future<void> _pickSensor() async {
    if (service.wantConnected) {
      final ok = await _confirm(
          'Sensör değiştirilsin mi?',
          'Başka bir sensör seçerseniz ${service.sensorName} bağlantısı kesilecek.',
          'Devam');
      if (!ok || !mounted) return;
    }
    final result = await Navigator.push<ScanResult>(
        context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (result == null) return;
    final name = result.device.platformName.isNotEmpty
        ? result.device.platformName
        : result.advertisementData.advName;
    await service.connectTo(result.device, name);
  }

  String _date(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.day)}.${two(t.month)}.${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Text(label),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.right)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final store = ReadingStore.instance;
        final first = service.hasSensor ? store.first(service.sensorId) : null;
        final latest = service.latest;
        final busy = service.link == LinkState.connecting || service.loadingHistory;
        final status = switch (service.link) {
          LinkState.connected => 'Bağlı',
          LinkState.connecting => 'Bağlanıyor...',
          LinkState.disconnected =>
            service.wantConnected ? 'Yeniden bağlanılacak' : 'Bağlı değil',
        };
        return ListView(padding: const EdgeInsets.all(12), children: [
          Text('Sensör', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          if (service.hasSensor)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  _row(service.sensorName, status),
                  const Divider(),
                  if (first != null) _row('İlk kayıt', _date(first.time)),
                  if (latest != null) _row('Son kayıt', _date(latest.time)),
                  if (latest != null)
                    _row('Sıcaklık', '${latest.tempC.toStringAsFixed(1)} °C'),
                  _row('Kayıtlı veri', '${store.count(service.sensorId)}'),
                ]),
              ),
            ),
          if (busy)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  Text(service.loadingHistory
                      ? 'Geçmiş veriler alınıyor: ${service.sessionReceived} kayıt'
                      : 'Sensöre bağlanılıyor...'),
                  if (service.loadingHistory && latest != null)
                    Text('Ulaşılan zaman: ${_date(latest.time)}'),
                ]),
              ),
            ),
          if (service.wantConnected)
            OutlinedButton.icon(
              onPressed: _disconnect,
              icon: const Icon(Icons.link_off),
              label: const Text('Bağlantıyı kes'),
            )
          else if (service.hasSensor)
            FilledButton.icon(
              onPressed: service.reconnect,
              icon: const Icon(Icons.link),
              label: const Text('Yeniden bağlan'),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: macCtl,
            onChanged: AppSettings.instance.setMac,
            decoration: const InputDecoration(
              labelText: 'MAC (isteğe bağlı) AA:BB:CC:DD:EE:FF',
              helperText: 'Bağlanmadan önce girin',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _pickSensor,
            icon: const Icon(Icons.add),
            label: Text(service.hasSensor ? 'Başka sensör ekle' : 'Sensör ekle'),
          ),
          const SizedBox(height: 12),
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.history),
              title: const Text('Bağlantı günlüğü'),
              children: [
                TextButton.icon(
                  onPressed: () => Clipboard.setData(ClipboardData(
                      text: service.log.reversed.take(300).toList().reversed.join('\n'))),
                  icon: const Icon(Icons.copy),
                  label: const Text('Log kopyala'),
                ),
                SizedBox(
                  height: 300,
                  child: ListView.builder(
                    reverse: true,
                    itemCount: service.log.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: Text(service.log[service.log.length - 1 - i],
                          style: const TextStyle(fontSize: 11, fontFamily: 'Courier')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

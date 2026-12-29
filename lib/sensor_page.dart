import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'algorithm.dart';
import 'chart.dart';
import 'scan_page.dart';
import 'sensor_service.dart';
import 'l10n.dart';
import 'store.dart';

class SensorPage extends StatefulWidget {
  const SensorPage({super.key});
  @override
  State<SensorPage> createState() => _SensorPageState();
}

class _SensorPageState extends State<SensorPage> {
  final service = SensorService.instance;
  final macCtl = TextEditingController(text: AppSettings.instance.mac);

  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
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
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Vazgeç'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _disconnect() async {
    final ok = await _confirm(
        tr('Emin misiniz?'),
        trf('{0} bağlantısı kesilecek. Yeniden bağlanana kadar yeni şeker verisi gelmeyecek.', [service.sensorName]),
        tr('Evet, kes'));
    if (ok) await service.disconnectByUser();
  }

  Future<void> _pickSensor() async {
    if (service.wantConnected) {
      final ok = await _confirm(
          tr('Sensör değiştirilsin mi?'),
          trf('Başka bir sensör seçerseniz {0} bağlantısı kesilecek.', [service.sensorName]),
          tr('Devam'));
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
    final days = [tr('Pzt'), tr('Sal'), tr('Çar'), tr('Per'), tr('Cum'), tr('Cmt'), tr('Paz')];
    String two(int v) => v.toString().padLeft(2, '0');
    return '${days[t.weekday - 1]} ${two(t.day)}.${two(t.month)}.${t.year} '
        '${two(t.hour)}:${two(t.minute)}';
  }

  String _span(Duration d) => trf('{0} gün {1} saat', [d.inDays, d.inHours % 24]);

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.right)),
        ]),
      );

  Widget _headerCard(String status) {
    final scheme = Theme.of(context).colorScheme;
    final latest = service.latest;
    final age = latest == null ? null : DateTime.now().difference(latest.time);
    final ageText = age == null
        ? ''
        : age.inSeconds < 60
            ? trf('{0} sn', [age.inSeconds < 0 ? 0 : age.inSeconds])
            : age.inMinutes < 60
                ? trf('{0} dk', [age.inMinutes])
                : trf('{0} sa', [age.inHours]);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Chip(label: Text('SIBI EU')),
            const SizedBox(width: 8),
            Expanded(
              child: Text(service.sensorName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18)),
            ),
            IconButton.filledTonal(
              tooltip: service.wantConnected ? tr('Bağlantıyı kes') : tr('Yeniden bağlan'),
              onPressed: service.wantConnected ? _disconnect : service.reconnect,
              icon: Icon(service.wantConnected ? Icons.pause : Icons.play_arrow),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            if (latest != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text('${AppSettings.instance.format(latest)}  •  $ageText',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(status,
                  style: TextStyle(
                      fontSize: 16,
                      color: service.link == LinkState.connected ? colorGood : null)),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _infoCard() {
    final store = ReadingStore.instance;
    final start = store.sensorStart(service.sensorId);
    final e = service.lastEntry;
    final now = DateTime.now();
    final expected = start?.add(ReadingStore.expectedLife);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          _row(tr('Adres (MAC)'),
              AppSettings.instance.mac.isEmpty ? 'girilmedi' : AppSettings.instance.mac),
          _row(tr('Başlangıç'), start == null ? '-' : _date(start)),
          _row(tr('Resmi bitiş'),
              start == null ? '-' : _date(start.add(ReadingStore.officialLife))),
          _row(tr('Beklenen bitiş'), expected == null ? '-' : trf('{0}\n(tahmini)', [_date(expected)])),
          _row(tr('Pil'), service.battery == null ? '-' : '%${service.battery}'),
          _row(
              tr('Kalan süre'),
              expected == null
                  ? '-'
                  : expected.isAfter(now)
                      ? _span(expected.difference(now))
                      : tr('tahmini süre doldu')),
          _row(tr('Sensör yaşı'), start == null ? '-' : _span(now.difference(start))),
          _row(tr('Model'), 'Sibionics EU'),
          _row(
              tr('Ham / Emp. / T'),
              e == null
                  ? '-'
                  : '${e.rawMmol.toStringAsFixed(1)} mmol • ${e.rawImpedance} • '
                      '${e.temperatureC.toStringAsFixed(1)} °C'),
          _row(tr('Kayıtlı veri'), '${store.count(service.sensorId)}'),
        ]),
      ),
    );
  }

  Widget _loadingCard() {
    final latest = service.hasSensor
        ? ReadingStore.instance.latest(service.sensorId)
        : null;
    double? progress;
    int? total;
    if (service.loadingHistory && latest != null && latest.index > 0) {
      // Sensör dakikada bir kayıt ürettiği için toplam tahmin edilebilir.
      total = latest.index + DateTime.now().difference(latest.time).inMinutes;
      if (total > 0) progress = (latest.index / total).clamp(0.0, 1.0).toDouble();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          LinearProgressIndicator(value: progress, minHeight: 8),
          const SizedBox(height: 10),
          Text(
              service.loadingHistory
                  ? tr('Geçmiş veriler alınıyor')
                  : tr('Sensöre bağlanılıyor...'),
              style: const TextStyle(fontSize: 16)),
          if (service.loadingHistory)
            Text(trf('Bu bağlantıda alınan: {0} kayıt', [service.sessionReceived])),
          if (progress != null)
            Text('%${(progress * 100).floor()}  (${latest!.index} / ~$total)'),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [service, AppSettings.instance, Algorithm.instance]),
      builder: (context, _) {
        final busy = service.link == LinkState.connecting || service.loadingHistory;
        final status = switch (service.link) {
          LinkState.connected => tr('Bağlı'),
          LinkState.connecting => tr('Bağlanıyor...'),
          LinkState.disconnected =>
            service.wantConnected ? tr('Yeniden bağlanılacak') : tr('Bağlı değil'),
        };
        return ListView(padding: const EdgeInsets.all(12), children: [
          Text('Sensör', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          if (busy) _loadingCard(),
          if (service.hasSensor) _headerCard(status),
          if (service.hasSensor) _infoCard(),
          const SizedBox(height: 8),
          TextField(
            controller: macCtl,
            onChanged: (v) {
              AppSettings.instance.setMac(v);
              setState(() {});
            },
            decoration: InputDecoration(
              labelText: tr('MAC (isteğe bağlı) AA:BB:CC:DD:EE:FF'),
              helperText: tr('Bağlanmadan önce girin'),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _pickSensor,
            icon: const Icon(Icons.add),
            label: Text(service.hasSensor ? tr('Başka sensör ekle') : tr('Sensör ekle')),
          ),
          const SizedBox(height: 12),
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.history),
              title: Text(tr('Bağlantı günlüğü')),
              children: [
                TextButton.icon(
                  onPressed: () => Clipboard.setData(ClipboardData(
                      text: service.log.reversed.take(300).toList().reversed.join('\n'))),
                  icon: const Icon(Icons.copy),
                  label: Text(tr('Log kopyala')),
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

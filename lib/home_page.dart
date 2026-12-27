import 'dart:async';

import 'package:flutter/material.dart';

import 'algorithm.dart';
import 'calibration.dart';
import 'calibration_page.dart';
import 'chart.dart';
import 'sensor_service.dart';
import 'store.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const ranges = {'1H': 1, '3H': 3, '6H': 6, '12H': 12, '24H': 24, '3D': 72};
  // Resmi süre 14 gün; JugglucoNG EU sensörde beklenen süreyi ~23,8 gün alıyor.
  static const sensorDays = 24;

  Timer? _tick;
  int hours = 3;
  DateTime? viewEnd; // null = canlı (şu an)

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _pan(Duration delta) {
    final now = DateTime.now();
    final next = (viewEnd ?? now).add(delta);
    setState(() => viewEnd = next.isBefore(now) ? next : null);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: viewEnd ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (day == null || !mounted) return;
    final end = DateTime(day.year, day.month, day.day + 1);
    setState(() {
      hours = 24;
      viewEnd = end.isBefore(now) ? end : null;
    });
  }

  /// Son 15 dakikadaki eğim. Veri eskiyse null.
  double? _slope(Reading latest) {
    if (DateTime.now().difference(latest.time).inMinutes >= 10) return null;
    return ReadingStore.instance.slope(latest.time);
  }

  IconData? _arrow(double? s) {
    if (s == null) return null;
    if (s >= 3) return Icons.keyboard_double_arrow_up;
    if (s >= 2) return Icons.north;
    if (s >= 1) return Icons.north_east;
    if (s > -1) return Icons.east;
    if (s > -2) return Icons.south_east;
    if (s > -3) return Icons.south;
    return Icons.keyboard_double_arrow_down;
  }

  Widget _valueCard(Reading? latest) {
    final scheme = Theme.of(context).colorScheme;
    final age = latest == null ? null : DateTime.now().difference(latest.time).inMinutes;
    final old = age == null || age >= 10;
    final arrow = latest == null ? null : _arrow(_slope(latest));
    final calibrated = Calibrations.instance
        .of(ReadingStore.keyFor(SensorService.instance.sensorId))
        .isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: old ? scheme.surfaceContainerHigh : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(36),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(latest == null ? '---' : AppSettings.instance.format(latest),
                  style: const TextStyle(fontSize: 68)),
            ),
          ),
          if (arrow != null) Icon(arrow, size: 44),
        ]),
        Text(
          '${AppSettings.instance.unit} • ${Algorithm.instance.active ? 'Sibionics orijinal' : 'ham'}${calibrated ? ' + kalibrasyon' : ''} • ${age == null ? 'veri yok' : age < 1 ? 'şimdi' : '$age dk önce'}',
          style: TextStyle(fontSize: 12, color: age != null && age >= 10 ? colorLow : null),
        ),
      ]),
    );
  }

  Widget _sensorCard(Reading? latest) {
    final service = SensorService.instance;
    final scheme = Theme.of(context).colorScheme;
    int? day;
    if (latest != null) {
      // Sensör dakikada bir kayıt üretir: başlangıç = son kayıt - sıra no.
      final start = latest.time.subtract(Duration(minutes: latest.index));
      day = DateTime.now().difference(start).inDays + 1;
    }
    final name = service.sensorName;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(
          service.link == LinkState.connected ? Icons.sensors : Icons.sensors_off,
          color: service.link == LinkState.connected ? colorGood : colorLow,
          size: 20,
        ),
        Text(name.isEmpty ? 'Sensör yok' : name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(day == null ? '-' : 'Gün $day / $sensorDays',
            style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 4),
        LinearProgressIndicator(value: day == null ? 0 : (day / sensorDays).clamp(0.0, 1.0).toDouble()),
      ]),
    );
  }

  Widget _rangeBar() {
    final scheme = Theme.of(context).colorScheme;
    Widget button(Widget child, bool selected, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? scheme.primaryContainer : null,
                borderRadius: BorderRadius.circular(16),
              ),
              child: child,
            ),
          ),
        );
    return Row(children: [
      button(const Icon(Icons.calendar_month, size: 20), false, _pickDate),
      for (final e in ranges.entries)
        button(Text(e.key), hours == e.value, () => setState(() => hours = e.value)),
    ]);
  }

  Widget _stat(String title, String value) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 12)),
              Text(value, style: const TextStyle(fontSize: 22, color: colorGood)),
            ]),
          ),
        ),
      );

  Widget _todayStats() {
    final s = AppSettings.instance;
    final now = DateTime.now();
    final list = ReadingStore.instance.between(DateTime(now.year, now.month, now.day), now);
    var tir = '-', avg = '-', gmi = '-';
    if (list.isNotEmpty) {
      final inRange =
          list.where((r) => r.mgdl >= s.targetLow && r.mgdl <= s.targetHigh).length;
      final mean = list.fold<double>(0, (sum, r) => sum + r.mgdl) / list.length;
      tir = '%${(inRange * 100 / list.length).round()}';
      avg = s.formatMgdl(mean);
      gmi = '%${(3.31 + 0.02392 * mean).toStringAsFixed(1)}';
    }
    return Row(children: [
      _stat('Bugün TIR', tir),
      _stat('Ortalama', avg),
      _stat('A1C (GMI)', gmi),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final service = SensorService.instance;
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(
          [service, settings, Calibrations.instance, Algorithm.instance]),
      builder: (context, _) {
        final latest = service.latest;
        // Tarih ve gün hesabı algoritmadan bağımsız, ham kayıttan yapılır.
        final rawLatest = service.hasSensor
            ? ReadingStore.instance.latest(service.sensorId)
            : null;
        final end = viewEnd ?? DateTime.now();
        final start = end.subtract(Duration(hours: hours));
        final readings = ReadingStore.instance.between(start, end);
        final recent = ReadingStore.instance
            .between(DateTime.now().subtract(const Duration(hours: 1)), DateTime.now())
            .reversed
            .toList();
        return ListView(padding: const EdgeInsets.all(12), children: [
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 5, child: _valueCard(latest)),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: _sensorCard(rawLatest)),
            ]),
          ),
          if (Algorithm.instance.active && Algorithm.instance.busy)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  'Algoritma hesaplanıyor: ${Algorithm.instance.done} / ${Algorithm.instance.total}'),
            ),
          if (service.loadingHistory)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(children: [
                const LinearProgressIndicator(),
                Text('Geçmiş veriler alınıyor: ${service.sessionReceived}'),
              ]),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 300,
            child: GlucoseChart(readings: readings, start: start, end: end, onPan: _pan),
          ),
          if (viewEnd != null)
            TextButton.icon(
              onPressed: () => setState(() => viewEnd = null),
              icon: const Icon(Icons.fast_forward),
              label: Text('${end.day}.${end.month}.${end.year} ${hm(end)} • Şimdiye dön'),
            ),
          const SizedBox(height: 8),
          _rangeBar(),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CalibrationPage())),
            icon: const Icon(Icons.bloodtype),
            label: const Text('Kalibrasyon'),
          ),
          const SizedBox(height: 8),
          _todayStats(),
          const SizedBox(height: 8),
          for (final r in recent)
            ListTile(
              dense: true,
              leading: Text(hm(r.time), style: const TextStyle(fontSize: 14)),
              trailing: Text(settings.format(r), style: const TextStyle(fontSize: 20)),
            ),
        ]);
      },
    );
  }
}

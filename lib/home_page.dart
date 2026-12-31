import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'algorithm.dart';
import 'calibration.dart';
import 'chart.dart';
import 'entry_sheet.dart';
import 'insulin.dart';
import 'metrics.dart';
import 'midnight.dart';
import 'sensor_service.dart';
import 'smoothing.dart';
import 'l10n.dart';
import 'motion.dart';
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
  static Map<int, String> get periods => {1: tr('Bugün'), 7: tr('7 gün'), 14: tr('14 gün'), 30: tr('30 gün')};

  Timer? _tick;
  int hours = 3;
  int period = 1;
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

  /// Büyük değer kutusu: solu yuvarlak, sağı az yuvarlak.
  Widget _valueCard(Reading? latest, Trend trend) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppSettings.instance;
    final age = latest == null ? null : DateTime.now().difference(latest.time).inMinutes;
    final old = age == null || age >= 10;
    final calibrated = Calibrations.instance
        .of(ReadingStore.keyFor(SensorService.instance.sensorId))
        .isNotEmpty;
    final d = trend.delta;
    return AnimatedContainer(
      duration: motion(context),
      height: 132,
      padding: const EdgeInsets.fromLTRB(28, 8, 16, 8),
      decoration: BoxDecoration(
        color: old ? scheme.surfaceContainerHigh : scheme.primaryContainer,
        borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(66), right: Radius.circular(18)),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Expanded(
          child: Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Swap(latest == null ? '---' : s.format(latest),
                    child: Text(latest == null ? '---' : s.format(latest),
                        style: TextStyle(fontSize: 72, color: scheme.onPrimaryContainer))),
              ),
            ),
            if (!old)
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                AnimatedRotation(
                  turns: trend.angle / 360,
                  duration: motion(context, 500),
                  curve: Curves.easeOutBack,
                  child: Icon(Icons.arrow_forward, size: 46, color: scheme.onPrimaryContainer),
                ),
                if (d != null)
                  Text('${d >= 0 ? '+' : '-'}${s.formatMgdl(d.abs())}',
                      style: TextStyle(fontSize: 14, color: scheme.onPrimaryContainer)),
              ]),
          ]),
        ),
        Text(
          '${s.unit} • ${Algorithm.instance.active ? tr('Sibionics orijinal') : tr('ham')}${calibrated ? ' + ${tr('kal.')}' : ''} • ${age == null ? tr('veri yok') : age < 1 ? tr('şimdi') : '$age ${tr('dk önce')}'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: age != null && age >= 10 ? colorLow : null),
        ),
      ]),
    );
  }

  /// Sensör kutusu: gürültü, ad, gün. Arka plan sensör ömrü kadar dolar.
  Widget _sensorCard(Reading? rawLatest, Trend trend) {
    final service = SensorService.instance;
    final scheme = Theme.of(context).colorScheme;
    int? day;
    var progress = 0.0;
    if (rawLatest != null) {
      // Sensör dakikada bir kayıt üretir: başlangıç = son kayıt - sıra no.
      final start = rawLatest.time.subtract(Duration(minutes: rawLatest.index));
      final elapsed = DateTime.now().difference(start);
      day = elapsed.inDays + 1;
      progress = (elapsed.inMinutes / (sensorDays * 1440)).clamp(0.0, 1.0).toDouble();
    }
    final noise = trend.noise;
    final noiseColor = noise == null
        ? scheme.onSurfaceVariant
        : noise < 10
            ? colorGood
            : noise < 25
                ? const Color(0xFF9CCC65)
                : noise < 60
                    ? const Color(0xFFE5B53D)
                    : colorLow;
    final connected = service.link == LinkState.connected;
    final name = service.sensorName;
    return ClipRRect(
      borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(36), right: Radius.circular(56)),
      child: Container(
        height: 132,
        color: scheme.surfaceContainerHigh,
        child: Stack(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress),
            duration: motion(context, 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: ColoredBox(color: colorGood.withAlpha(60)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Pulse(
                        active: connected,
                        child: Icon(connected ? Icons.graphic_eq : Icons.sensors_off,
                            color: connected ? noiseColor : colorLow, size: 20)),
                    const SizedBox(width: 6),
                    Text(noise == null ? '-' : noise.toStringAsFixed(1).replaceAll('.', ','),
                        style: TextStyle(color: noiseColor, fontSize: 15)),
                  ]),
                  const SizedBox(height: 4),
                  Text(name.isEmpty ? tr('Sensör yok') : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(day == null ? '-' : '$day / $sensorDays',
                      style: const TextStyle(fontSize: 22)),
                ]),
          ),
        ]),
      ),
    );
  }

  Widget _midnightCard(Reading? latest, Reading? raw, Trend trend) {
    final s = AppSettings.instance;
    final service = SensorService.instance;
    final now = DateTime.now();
    final list = ReadingStore.instance.between(DateTime(now.year, now.month, now.day), now);
    final age = latest == null ? null : now.difference(latest.time).inMinutes;
    final calibrated = Calibrations.instance
        .of(ReadingStore.keyFor(service.sensorId))
        .isNotEmpty;
    var avg = '-', tir = '-', day = '-';
    var progress = 0.0;
    if (list.isNotEmpty) {
      avg = s.formatMgdl(list.fold<double>(0, (a, r) => a + r.mgdl) / list.length);
      final n = list.where((r) => r.mgdl >= s.targetLow && r.mgdl <= s.targetHigh).length;
      tir = '${(n * 100 / list.length).round()}%';
    }
    if (raw != null) {
      final used = now.difference(raw.time.subtract(Duration(minutes: raw.index)));
      day = '${used.inDays + 1} / $sensorDays';
      progress = (used.inMinutes / (sensorDays * 1440)).clamp(0.0, 1.0).toDouble();
    }
    return MidnightCard(
      value: latest == null ? '---' : s.format(latest),
      unit: s.unit,
      source:
          '${Algorithm.instance.active ? tr('Sibionics orijinal') : tr('ham')}${calibrated ? ' + ${tr('kal.')}' : ''}',
      age: age == null ? tr('veri yok') : age < 1 ? tr('şimdi') : '$age ${tr('dk önce')}',
      trend: (trend.velocity ?? 0) >= 1
          ? tr('Yükseliyor')
          : (trend.velocity ?? 0) <= -1
              ? tr('Düşüyor')
              : tr('Sabit'),
      status: latest == null || age == null || age >= 10
          ? '-'
          : latest.mgdl > s.targetHigh
              ? tr('Şimdi yüksek')
              : latest.mgdl < s.targetLow
                  ? tr('Şimdi düşük')
                  : tr('Şimdi hedefte'),
      angle: age == null || age >= 10 ? null : trend.angle,
      avg: avg,
      tir: tir,
      day: day,
      progress: progress,
      sensor: service.sensorName.isEmpty ? tr('Sensör yok') : service.sensorName,
    );
  }

  Widget _midnightRangeBar() => MidnightSegments([
        (const Icon(Icons.calendar_month), false, _pickDate),
        for (final e in ranges.entries)
          (Text(e.key), hours == e.value, () => setState(() => hours = e.value)),
      ]);

  Widget _pills(Reading? latest, Trend trend) {
    final s = AppSettings.instance;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final insulin = Insulin.instance.doses
        .where((d) => !d.deleted && !d.time.isBefore(today))
        .fold<double>(0, (a, d) => a + d.units);
    final v = trend.velocity;
    final fresh = latest != null && now.difference(latest.time).inMinutes < 10;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        MidnightPill(tr('Şeker'), latest != null && fresh ? '${s.format(latest)} ${s.unit}' : '-'),
        MidnightPill(tr('Bugünkü insülin'),
            '${insulin.toStringAsFixed(insulin == insulin.roundToDouble() ? 0 : 1)} U'),
        MidnightPill(
            tr('Eğilim'),
            v == null || !fresh
                ? '-'
                : '${v >= 0 ? '+' : '-'}${s.formatMgdl(v.abs())} ${s.unit}/${tr('dk')}'),
      ]),
    );
  }

  Widget _rangeBar() {
    final scheme = Theme.of(context).colorScheme;
    Widget button(Widget child, bool selected, VoidCallback onTap, {int flex = 2}) => TweenAnimationBuilder<double>(
          tween: Tween(end: flex * 100.0),
          duration: motion(context),
          curve: Curves.easeOutCubic,
          builder: (_, f, child) => Expanded(flex: f.round(), child: child!),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: AnimatedContainer(
              duration: motion(context),
              decoration: BoxDecoration(
                color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(selected ? 20 : 8),
              ),
              child: Material(type: MaterialType.transparency, child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onTap,
                child: SizedBox(height: 40, child: Center(child: child)),
              )),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(children: [
        button(const Icon(Icons.calendar_month, size: 20), true, _pickDate),
        for (final e in ranges.entries)
          button(
            FittedBox(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (hours == e.value) const Icon(Icons.schedule, size: 16),
                if (hours == e.value) const SizedBox(width: 3),
                Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
            hours == e.value,
            () => setState(() => hours = e.value),
            flex: hours == e.value ? 3 : 2,
          ),
      ]),
    );
  }

  Widget _statBox(Widget child, {int flex = 3, Color? color}) => Expanded(
        flex: flex,
        child: Container(
          height: 66,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: color ??
                Color.alphaBlend(
                    colorGood.withAlpha(30), Theme.of(context).colorScheme.surfaceContainerHigh),
            borderRadius: BorderRadius.circular(18),
          ),
          child: child,
        ),
      );

  Widget _stat(String title, String value) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, maxLines: 1, style: const TextStyle(fontSize: 12)),
        FittedBox(child: Text(value, style: const TextStyle(fontSize: 21, color: colorGood))),
      ]);

  Widget _stats() {
    final s = AppSettings.instance;
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day - (period - 1));
    final list = ReadingStore.instance.between(from, now);
    var tir = '-', avg = '-', gmi = '-';
    var share = 0.0;
    if (list.isNotEmpty) {
      final inRange =
          list.where((r) => r.mgdl >= s.targetLow && r.mgdl <= s.targetHigh).length;
      final mean = list.fold<double>(0, (sum, r) => sum + r.mgdl) / list.length;
      share = inRange / list.length;
      tir = '${(share * 100).round()}%';
      avg = s.formatMgdl(mean);
      gmi = '${(3.31 + 0.02392 * mean).toStringAsFixed(1).replaceAll('.', ',')}%';
    }
    return Row(children: [
      _statBox(
        color: scheme.surfaceContainerHigh,
        PopupMenuButton<int>(
          initialValue: period,
          onSelected: (v) => setState(() => period = v),
          itemBuilder: (_) => [
            for (final e in periods.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
          ],
          child: Center(
            child: FittedBox(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(periods[period]!,
                    style: TextStyle(color: scheme.primary, fontWeight: FontWeight.bold)),
                Icon(Icons.unfold_more, size: 18, color: scheme.primary),
              ]),
            ),
          ),
        ),
      ),
      _statBox(Row(children: [
        Expanded(child: _stat('TIR', tir)),
        Container(
          width: 5,
          alignment: Alignment.bottomCenter,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: share),
            duration: motion(context, 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => FractionallySizedBox(heightFactor: v, child: child),
            child: Container(
                decoration: BoxDecoration(
                    color: colorGood, borderRadius: BorderRadius.circular(3))),
          ),
        ),
      ])),
      _statBox(_stat(tr('Ortalama'), avg), flex: 4),
      _statBox(_stat('A1C (GMI)', gmi), flex: 4),
    ]);
  }

  String _noteKey(Reading r) =>
      'note_${ReadingStore.keyFor(SensorService.instance.sensorId)}_${r.timeMs}';

  Future<void> _editNote(Reading r) async {
    final prefs = AppSettings.instance.prefs;
    final key = _noteKey(r);
    var text = prefs.getString(key) ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${tr('Not')} • ${hm(r.time)}'),
        content: TextFormField(
          initialValue: text,
          autofocus: true,
          onChanged: (v) => text = v,
          decoration: InputDecoration(hintText: tr('Yemek, insülin, spor...')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Vazgeç'))),
          FilledButton(onPressed: () => Navigator.pop(c, text), child: Text(tr('Kaydet'))),
        ],
      ),
    );
    if (result == null) return;
    if (result.trim().isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, result.trim());
    }
    if (mounted) setState(() {});
  }

  /// Satırda gösterilecek o dakikaya ait insülin ve not.
  String _rowText(Reading r) => [
        for (final d in Insulin.instance.doses)
          if (d.timeMs >= r.timeMs - 30000 && d.timeMs < r.timeMs + 30000) d.label,
        if (AppSettings.instance.prefs.getString(_noteKey(r)) != null)
          AppSettings.instance.prefs.getString(_noteKey(r))!,
      ].join(' • ');

  /// Son bir saatin ölçümleri (en yeni üstte).
  Widget _recent(List<Reading> recent) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppSettings.instance;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Column(children: [
        for (var i = 0; i < recent.length; i++)
          Container(
            color: i == 0 ? scheme.surfaceContainerHigh : scheme.surfaceContainer,
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
            child: Row(children: [
              Text(hm(recent[i].time),
                  style: TextStyle(fontSize: 16, fontWeight: i == 0 ? FontWeight.bold : null)),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                visualDensity: VisualDensity.compact,
                tooltip: tr('Ekle'),
                icon: const Icon(Icons.add, size: 18),
                onPressed: () => showEntrySheet(context,
                    at: recent[i].time, onNote: () => _editNote(recent[i])),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_rowText(recent[i]),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text(s.format(recent[i]), style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 16),
              Transform.rotate(
                angle: Trend.from(recent.sublist(i, math.min(i + 30, recent.length))).angle *
                    math.pi /
                    180,
                child: Icon(Icons.arrow_forward, size: 20, color: scheme.onSurfaceVariant),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _pad(Widget child) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: child);

  @override
  Widget build(BuildContext context) {
    final service = SensorService.instance;
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(
          [service, settings, Calibrations.instance, Algorithm.instance, Insulin.instance]),
      builder: (context, _) {
        final latest = Smoothing.current(service.latest);
        // Tarih ve gün hesabı algoritmadan bağımsız, ham kayıttan yapılır.
        final rawLatest =
            service.hasSensor ? ReadingStore.instance.latest(service.sensorId) : null;
        final trend = Trend.of(latest);
        final now = DateTime.now();
        final live = viewEnd == null;
        final fresh = latest != null && now.difference(latest.time).inMinutes < 5;
        final predict = settings.showPrediction &&
            live &&
            fresh &&
            hours <= 6 &&
            trend.velocity != null;
        final dataEnd = viewEnd ?? now;
        final start = dataEnd.subtract(Duration(hours: hours));
        // Tahmin açıksa sağda boşluk bırak.
        final end = predict ? dataEnd.add(Duration(minutes: hours * 10)) : dataEnd;
        final readings = Smoothing.range(start, dataEnd, settings.smoothChart);
        final recent = Smoothing.range(
                now.subtract(const Duration(hours: 1)), now, settings.smoothCurrent)
            .reversed
            .toList();
        return Stack(children: [
          ListView(padding: const EdgeInsets.only(top: 12, bottom: 90), children: [
            if (settings.midnight) ...[
              _pad(MidnightHeader(
                  connected: service.link == LinkState.connected,
                  subtitle:
                      '${service.link == LinkState.connected ? tr('Bağlı') : tr('Bağlı değil')} • Sibionics',
                  onAdd: () => showEntrySheet(context))),
              _pad(_midnightCard(latest, rawLatest, trend)),
            ] else
            _pad(Row(children: [
              Expanded(flex: 7, child: _valueCard(latest, trend)),
              const SizedBox(width: 6),
              Expanded(flex: 3 + 1, child: _sensorCard(rawLatest, trend)),
            ])),
            if (Algorithm.instance.active && Algorithm.instance.busy)
              _pad(Text(
                  '${tr('Algoritma hesaplanıyor')}: ${Algorithm.instance.done} / ${Algorithm.instance.total}')),
            if (service.loadingHistory)
              _pad(Column(children: [
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
                Text('${tr('Geçmiş veriler alınıyor')}: ${service.sessionReceived}'),
              ])),
            const SizedBox(height: 16),
            SizedBox(
              height: 340,
              child: Replay(trigger: hours, wipe: true, child: GlucoseChart(
                readings: readings,
                start: start,
                end: end,
                onPan: _pan,
                velocity: predict ? trend.velocity : null,
                doses: Insulin.instance.doses,
                fingersticks: service.hasSensor
                    ? Calibrations.instance.of(ReadingStore.keyFor(service.sensorId))
                    : const [],
              )),
            ),
            if (!live)
              TextButton.icon(
                onPressed: () => setState(() => viewEnd = null),
                icon: const Icon(Icons.fast_forward),
                label: Text(
                    '${dataEnd.day}.${dataEnd.month}.${dataEnd.year} ${hm(dataEnd)} • ${tr('Şimdiye dön')}'),
              ),
            const SizedBox(height: 10),
            _pad(settings.midnight ? _midnightRangeBar() : _rangeBar()),
            if (settings.midnight) ...[
              const SizedBox(height: 10),
              _pad(_pills(latest, trend)),
            ],
            const SizedBox(height: 14),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _stats()),
            const SizedBox(height: 12),
            _pad(_recent(recent)),
          ]),
          if (!settings.midnight)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton(
              heroTag: 'entry',
              tooltip: tr('İnsülin veya kalibrasyon ekle'),
              onPressed: () => showEntrySheet(context),
              child: const Icon(Icons.add),
            ),
          ),
        ]);
      },
    );
  }
}

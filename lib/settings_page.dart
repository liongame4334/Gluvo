import 'package:flutter/material.dart';

import 'algorithm.dart';
import 'alerts.dart';
import 'l10n.dart';
import 'live_activity.dart';
import 'midnight.dart';
import 'onboarding.dart';
import 'sensor_service.dart';
import 'smoothing.dart';
import 'sounds.dart';
import 'store.dart';
import 'theme_picker.dart';

const appVersion = '0.17.0';

/// Ayarlar ana menüsü: her konu kendi sayfasında.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([settings, SensorService.instance]),
      builder: (context, _) {
        final midnight = settings.midnight;
        Widget item(IconData icon, String title, String subtitle, Widget page) {
          final tile = ListTile(
            leading: Icon(icon, color: midnight ? midnightBlue : null),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
          );
          return midnight ? tile : Card(child: tile);
        }

        final general = [
          item(Icons.language, 'Dil / Language', languages[settings.lang]!,
              const LanguagePage()),
          item(Icons.palette, tr('Görünüm'), tr('Tema, renk, birim'),
              const AppearancePage()),
        ];
        final data = [
          item(
              Icons.straighten,
              tr('Alt ve üst sınır'),
              '${settings.formatMgdl(settings.targetLow)} - ${settings.formatMgdl(settings.targetHigh)} ${settings.unit}',
              const TargetPage()),
          item(Icons.functions, tr('Algoritma'),
              settings.useOriginal ? tr('Sibionics orijinal') : tr('Ham veri'),
              const AlgorithmPage()),
          item(
              Icons.waves,
              tr('Yumuşatma ve gürültü'),
              [tr('Kapalı'), tr('Gürültü filtresi'), tr('Ortalama')][settings.smoothMode],
              const SmoothingPage()),
        ];
        final other = [
          item(Icons.cloud_upload, 'Nightscout',
              settings.nsEnabled ? tr('Etkin') : tr('Kapalı'), const NightscoutPage()),
          item(Icons.alarm, tr('Alarmlar'), tr('Düşük, yüksek, veri kesilmesi'),
              const AlarmPage()),
          item(Icons.notifications, tr('Bildirimler'),
              settings.notifyEveryReading ? tr('Açık') : tr('Kapalı'),
              const NotificationPage()),
          item(Icons.lock, tr('Kilit ekranı ve grafik'),
              settings.liveActivity ? tr('Gösterge açık') : tr('Gösterge kapalı'),
              const LockScreenPage()),
          item(Icons.auto_fix_high, tr('Kurulum sihirbazı'),
              tr('Adım adım yeniden ayarla'), const OnboardingPage()),
        ];
        final version = 'Gluvo  •  ${tr('sürüm')} $appVersion';

        if (!midnight) {
          return ListView(padding: const EdgeInsets.all(12), children: [
            Text(tr('Ayarlar'), style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            ...general,
            ...data,
            ...other,
            const SizedBox(height: 24),
            Center(child: Text(version)),
          ]);
        }

        Widget group(List<Widget> tiles) => Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 56),
                  tiles[i],
                ],
              ]),
            );
        final service = SensorService.instance;
        final latest =
            service.hasSensor ? ReadingStore.instance.latest(service.sensorId) : null;
        // Sensör dakikada bir kayıt üretir: sıra no = geçen dakika.
        final day = latest == null
            ? null
            : (DateTime.now().difference(latest.time).inMinutes + latest.index) ~/ 1440 + 1;
        return ListView(padding: const EdgeInsets.all(12), children: [
          Row(children: [
            Expanded(
              child: Text(tr('Ayarlar'),
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
            ),
            Image.asset('assets/icon/AppIcon.png', width: 44, height: 44),
          ]),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
                '${settings.useOriginal ? tr('Sibionics orijinal') : tr('Ham veri')} • ${service.link == LinkState.connected ? tr('Bağlı') : tr('Bağlı değil')}',
                style: const TextStyle(color: midnightMuted)),
          ),
          MidnightSection(tr('GENEL')),
          group(general),
          MidnightSection(tr('SENSÖR VE VERİ')),
          group(data),
          MidnightSection(tr('BAĞLANTI VE UYARILAR')),
          group(other),
          const SizedBox(height: 16),
          Text(
              day == null
                  ? version
                  : '$version  •  ${trf('Sensör günü {0}', [day])}  •  ${service.sensorName}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: midnightMuted, fontSize: 12)),
        ]);
      },
    );
  }
}

/// Alt sayfaların ortak iskeleti.
class _Sub extends StatelessWidget {
  final String title;
  final List<Widget> Function(BuildContext) children;
  const _Sub(this.title, this.children);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListenableBuilder(
          listenable: Listenable.merge(
              [AppSettings.instance, SensorService.instance, Algorithm.instance]),
          builder: (context, _) =>
              ListView(padding: const EdgeInsets.all(12), children: children(context)),
        ),
      );
}

Widget _stepper(String title, String value, VoidCallback less, VoidCallback more) =>
    ListTile(
      title: Text(title),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(onPressed: less, icon: const Icon(Icons.remove_circle_outline)),
        SizedBox(width: 56, child: Text(value, textAlign: TextAlign.center)),
        IconButton(onPressed: more, icon: const Icon(Icons.add_circle_outline)),
      ]),
    );

/// Açarken bildirim izni ister.
Future<void> _enable(BuildContext context, String key, bool v) async {
  if (v && !await Alerts.instance.requestPermission()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('Bildirim izni yok. iPhone Ayarlar → Bildirimler\'den açın.'))));
    }
    return;
  }
  AppSettings.instance.setBool(key, v);
  if (key == 'signal_alarm' && !v) await Alerts.instance.cancelSignalLoss();
}

class LockScreenPage extends StatelessWidget {
  const LockScreenPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Kilit ekranı ve grafik'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([s, LiveActivity.status]),
        builder: (context, _) => ListView(children: [
          SwitchListTile(
            title: Text(tr('Kilit ekranında şeker göstergesi')),
            subtitle: Text(
                tr('iOS 16.1 veya üstü. En çok 8 saat açık kalır; uygulamayı açınca süre yenilenir.')),
            value: s.liveActivity,
            onChanged: (v) async {
              s.setBool('live_activity', v);
              if (v) {
                await LiveActivity.update();
              } else {
                await LiveActivity.end();
              }
            },
          ),
          if (s.liveActivity && LiveActivity.status.value != null)
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(LiveActivity.status.value!),
            ),
          SwitchListTile(
            title: Text(tr('Grafikte tahmin çizgisi')),
            subtitle: Text(
                tr('Yalnızca son eğilimi uzatır. İnsülin veya yemek kararı için kullanma.')),
            value: s.showPrediction,
            onChanged: (v) => s.setBool('show_prediction', v),
          ),
        ]),
      ),
    );
  }
}

/// TIR, grafik bandı ve renkler bu sınırlara göre hesaplanır.
class TargetPage extends StatelessWidget {
  const TargetPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    void target(double low, double high) {
      if (low >= 55 && high <= 250 && high - low >= 30) {
        s.setTargets(low, high);
        LiveActivity.update();
      }
    }

    return _Sub(
        tr('Alt ve üst sınır'),
        (context) => [
              _stepper(
                  '${tr('Alt sınır')} (${s.unit})',
                  s.formatMgdl(s.targetLow),
                  () => target(s.targetLow - 1, s.targetHigh),
                  () => target(s.targetLow + 1, s.targetHigh)),
              _stepper(
                  '${tr('Üst sınır')} (${s.unit})',
                  s.formatMgdl(s.targetHigh),
                  () => target(s.targetLow, s.targetHigh - 2),
                  () => target(s.targetLow, s.targetHigh + 2)),
              ListTile(title: Text(tr('Hazır aralıklar'))),
              Wrap(spacing: 8, children: [
                for (final (low, high) in [(70.0, 180.0), (70.0, 140.0), (65.0, 162.0)])
                  ChoiceChip(
                    label: Text('${s.formatMgdl(low)} - ${s.formatMgdl(high)}'),
                    selected: s.targetLow == low && s.targetHigh == high,
                    onSelected: (_) => target(low, high),
                  ),
              ]),
              ListTile(
                title: Text(tr('TIR, grafikteki yeşil bant ve renkler bu aralığa göre değişir.')),
                subtitle: Text(
                    tr('Alarm sınırları ayrıdır; Alarmlar sekmesinden ayarlanır. 70-180 en çok kullanılan TIR aralığıdır.')),
              ),
            ]);
  }
}

class SmoothingPage extends StatelessWidget {
  const SmoothingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    void number(String key, int v) {
      s.setNumber(key, v);
      LiveActivity.update();
    }

    return _Sub(
        tr('Yumuşatma ve gürültü'),
        (context) => [
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: Smoothing.off, label: Text(tr('Kapalı'))),
                  ButtonSegment(value: Smoothing.kalman, label: Text(tr('Filtre'))),
                  ButtonSegment(value: Smoothing.average, label: Text(tr('Ortalama'))),
                ],
                selected: {s.smoothMode},
                onSelectionChanged: (v) => number('smooth_mode', v.first),
              ),
              ListTile(
                title: Text([
                  tr('Değerler olduğu gibi gösterilir.'),
                  tr('Gürültü filtresi (önerilen): tek tük sıçramaları büyük ölçüde yok sayar, devam eden yükseliş ve düşüşü takip eder.'),
                  tr('Seçilen süre içindeki değerlerin ortalaması alınır.'),
                ][s.smoothMode]),
              ),
              if (s.smoothMode == Smoothing.average)
                Wrap(spacing: 8, children: [
                  for (final m in Smoothing.windows)
                    ChoiceChip(
                      label: Text('$m ${tr('dk')}'),
                      selected: s.smoothMinutes == m,
                      onSelected: (_) => number('smooth_minutes', m),
                    ),
                ]),
              if (s.smoothMode != Smoothing.off) ...[
                const Divider(),
                ListTile(title: Text(tr('Nerede uygulansın?'))),
                for (final (key, title, value) in [
                  ('smooth_chart', tr('Grafik'), s.smoothChart),
                  ('smooth_current', tr('Güncel değer, ok, alarmlar, kilit ekranı'), s.smoothCurrent),
                  ('smooth_sent', tr('Nightscout\'a gönderilen'), s.smoothSent),
                ])
                  SwitchListTile(
                    title: Text(tr(title)),
                    value: value,
                    onChanged: (v) {
                      s.setBool(key, v);
                      LiveActivity.update();
                    },
                  ),
                ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text(
                      tr('Yumuşatma, ani düşüşü birkaç dakika geç gösterebilir. Belirtiniz varsa parmaktan ölçün. 54 mg/dL altındaki ölçümde alarm yumuşatılmamış değeri kullanır. Kayıtlı veriler değişmez.')),
                ),
              ],
            ]);
  }
}

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return _Sub(
        tr('Görünüm'),
        (context) => [
              ListTile(title: Text(tr('Tema'))),
              const ThemePicker(),
              ListTile(title: Text(tr('Birim'))),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text('mg/dL')),
                  ButtonSegment(value: false, label: Text('mmol/L')),
                ],
                selected: {s.useMgdl},
                onSelectionChanged: (v) => s.setMgdl(v.first),
              ),
            ]);
  }
}

Widget _tonePicker(String alarm) {
  final s = AppSettings.instance;
  return ListTile(
    title: Text(tr('Ses')),
    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
      DropdownButton<String>(
        value: s.tone(alarm),
        items: [
          for (final e in AlarmSounds.names.entries)
            DropdownMenuItem(value: e.key, child: Text(tr(e.value))),
        ],
        onChanged: (v) {
          if (v != null) s.setTone(alarm, v);
        },
      ),
      IconButton(
        tooltip: tr('Dinle'),
        icon: const Icon(Icons.play_arrow),
        onPressed: () async {
          if (await Alerts.instance.requestPermission()) {
            await Alerts.instance.preview(s.tone(alarm));
          }
        },
      ),
    ]),
  );
}

class AlarmPage extends StatelessWidget {
  const AlarmPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return _Sub(
        tr('Alarmlar'),
        (context) => [
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      tr('Bu alarmlara tek başına güvenmeyin. iPhone sessizde veya Odak/Uyku modundaysa ses çıkmayabilir. Uygulama kapatılırsa düşük/yüksek alarmı gelmez.')),
                ),
              ),
              SwitchListTile(
                title: Text(tr('Düşük şeker alarmı')),
                value: s.lowAlarm,
                onChanged: (v) => _enable(context, 'low_alarm', v),
              ),
              _stepper(
                  tr('Düşük sınırı'),
                  s.formatMgdl(s.lowLimit),
                  () => s.setNumber('low_limit', (s.lowLimit - 5).clamp(55, 100)),
                  () => s.setNumber('low_limit', (s.lowLimit + 5).clamp(55, 100))),
              _tonePicker('low'),
              const Divider(),
              SwitchListTile(
                title: Text(tr('Yüksek şeker alarmı')),
                value: s.highAlarm,
                onChanged: (v) => _enable(context, 'high_alarm', v),
              ),
              _stepper(
                  tr('Yüksek sınırı'),
                  s.formatMgdl(s.highLimit),
                  () => s.setNumber('high_limit', (s.highLimit - 10).clamp(140, 400)),
                  () => s.setNumber('high_limit', (s.highLimit + 10).clamp(140, 400))),
              _tonePicker('high'),
              const Divider(),
              _stepper(
                  tr('Alarm tekrarı (dk)'),
                  '${s.repeatMinutes}',
                  () => s.setNumber('repeat_min', (s.repeatMinutes - 5).clamp(5, 60)),
                  () => s.setNumber('repeat_min', (s.repeatMinutes + 5).clamp(5, 60))),
              const Divider(),
              SwitchListTile(
                title: Text(tr('Veri kesilme alarmı')),
                subtitle: Text(tr('İlk yeni veriden sonra devreye girer')),
                value: s.signalAlarm,
                onChanged: (v) => _enable(context, 'signal_alarm', v),
              ),
              _stepper(
                  tr('Kaç dakika sonra'),
                  '${s.signalMinutes}',
                  () => s.setNumber('signal_min', (s.signalMinutes - 5).clamp(10, 60)),
                  () => s.setNumber('signal_min', (s.signalMinutes + 5).clamp(10, 60))),
              _tonePicker('signal'),
            ]);
  }
}

class NotificationPage extends StatelessWidget {
  const NotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return _Sub(
        tr('Bildirimler'),
        (context) => [
              SwitchListTile(
                title: Text(tr('Yeni veride bildirim')),
                value: s.notifyEveryReading,
                onChanged: (v) => _enable(context, 'notify_reading', v),
              ),
              SwitchListTile(
                title: Text(tr('Eğilim oku ve delta')),
                subtitle: Text(tr('Ölçüm bildirimlerinde ve şeker alarmlarında gösterilir.')),
                value: s.notifyTrend,
                onChanged: (v) => s.setBool('notify_trend', v),
              ),
              SwitchListTile(
                title: Text(tr('Bildirim sesi')),
                value: s.notifySound,
                onChanged: (v) => s.setBool('notify_sound', v),
              ),
              ListTile(
                title: Text(tr('Bildirimi sil (saniye sonra)')),
                subtitle: Text(
                    tr('Akıllı saatte her ölçümün yeni bildirim olarak gelmesi için. Alarmlar silinmez.')),
              ),
              SegmentedButton<int>(
                segments: [
                  for (final n in [0, 5, 10, 15, 30])
                    ButtonSegment(value: n, label: Text(n == 0 ? tr('Silme') : '$n')),
                ],
                selected: {s.notifyClearSec},
                showSelectedIcon: false,
                onSelectionChanged: (v) => s.setNumber('notify_clear_sec', v.first),
              ),
              ListTile(title: Text(tr('Sıklık (dakika)'))),
              SegmentedButton<int>(
                segments: [
                  for (final m in [1, 5, 10, 15, 30])
                    ButtonSegment(value: m, label: Text('$m')),
                ],
                selected: {s.notifyMinutes},
                onSelectionChanged: (v) => s.setNumber('notify_min', v.first),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () async {
                  if (await Alerts.instance.requestPermission()) {
                    await Alerts.instance.test();
                  }
                },
                child: Text(tr('Deneme bildirimi gönder')),
              ),
            ]);
  }
}

class AlgorithmPage extends StatefulWidget {
  const AlgorithmPage({super.key});
  @override
  State<AlgorithmPage> createState() => _AlgorithmPageState();
}

class _AlgorithmPageState extends State<AlgorithmPage> {
  final settings = AppSettings.instance;
  late final sensCtl =
      TextEditingController(text: settings.sensitivity.toStringAsFixed(2));

  void _saveSensitivity() {
    final v = double.tryParse(sensCtl.text.trim().replaceAll(',', '.'));
    if (v == null || v < 0.8 || v > 2.5) {
      sensCtl.text = settings.sensitivity.toStringAsFixed(2);
      return;
    }
    if (v == settings.sensitivity) return;
    settings.setSensitivity(v);
    Algorithm.instance.recompute();
  }

  @override
  void dispose() {
    sensCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final algo = Algorithm.instance;
    return _Sub(
        tr('Algoritma'),
        (context) => [
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(tr('Ham veri'))),
                  ButtonSegment(
                      value: true,
                      enabled: algo.available,
                      label: Text(tr('Sibionics orijinal'))),
                ],
                selected: {algo.active},
                onSelectionChanged: (v) {
                  settings.setOriginal(v.first);
                  algo.update();
                },
              ),
              if (!algo.available)
                Text(tr('Algoritma kütüphanesi bu derlemede yüklenemedi.')),
              if (algo.busy) Text('${tr('Hesaplanıyor')}: ${algo.done} / ${algo.total}'),
              const SizedBox(height: 12),
              Focus(
                onFocusChange: (has) {
                  if (!has) _saveSensitivity();
                },
                child: TextField(
                  controller: sensCtl,
                  onSubmitted: (_) => _saveSensitivity(),
                  decoration: InputDecoration(
                    labelText: tr('Sensör hassasiyeti (0.80 - 2.50)'),
                    helperText: tr('Emin değilseniz 1.58 kalsın'),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ]);
  }
}

class NightscoutPage extends StatefulWidget {
  const NightscoutPage({super.key});
  @override
  State<NightscoutPage> createState() => _NightscoutPageState();
}

class _NightscoutPageState extends State<NightscoutPage> {
  final settings = AppSettings.instance;
  late final urlCtl = TextEditingController(text: settings.nsUrl);
  late final secretCtl = TextEditingController(text: settings.nsSecret);
  bool hideSecret = true;
  bool testing = false;
  String testResult = '';

  @override
  void dispose() {
    urlCtl.dispose();
    secretCtl.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() {
      testing = true;
      testResult = '';
    });
    final error = await SensorService.instance.testNightscout();
    if (!mounted) return;
    setState(() {
      testing = false;
      testResult = error ?? tr('Bağlantı başarılı');
    });
  }

  String _time(DateTime? t) => t == null ? '-' : t.toString().substring(0, 16);

  @override
  Widget build(BuildContext context) {
    final service = SensorService.instance;
    return _Sub(
        tr('Nightscout Ayarları'),
        (context) => [
              Card(
                color: settings.nsEnabled
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                child: SwitchListTile(
                  secondary: const Icon(Icons.cloud_upload),
                  title: Text(settings.nsEnabled ? tr('Etkin') : tr('Kapalı')),
                  subtitle: Text(tr('Son 20 dakikanın verisi yüklenir')),
                  value: settings.nsEnabled,
                  onChanged: (v) => settings.setNightscout(enabled: v),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    TextField(
                      controller: urlCtl,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      onChanged: (v) => settings.setNightscout(url: v),
                      decoration: InputDecoration(
                        labelText: tr("Nightscout URL'si"),
                        prefixIcon: Icon(Icons.link),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: secretCtl,
                      obscureText: hideSecret,
                      autocorrect: false,
                      onChanged: (v) => settings.setNightscout(secret: v),
                      decoration: InputDecoration(
                        labelText: tr('API sırrı'),
                        prefixIcon: const Icon(Icons.key),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(hideSecret
                              ? Icons.visibility
                              : Icons.visibility_off),
                          onPressed: () => setState(() => hideSecret = !hideSecret),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              OutlinedButton.icon(
                onPressed: testing ? null : _test,
                icon: const Icon(Icons.network_check),
                label: Text(testing ? tr('Deneniyor...') : tr('Bağlantıyı test et')),
              ),
              if (testResult.isNotEmpty)
                Padding(padding: const EdgeInsets.all(8), child: Text(testResult)),
              Card(
                child: ListTile(
                  title: Text(tr('Durum')),
                  subtitle: Text('${tr('Son deneme')}: ${_time(service.nsLastAttempt)}\n'
                      '${tr('Son başarılı')}: ${_time(service.nsLastSuccess)}'
                      '${service.nsLastError.isEmpty ? '' : '\n${tr('Hata')}: ${service.nsLastError}'}'),
                ),
              ),
            ]);
  }
}

const languages = {'tr': 'Türkçe', 'en': 'English', 'de': 'Deutsch', 'es': 'Español'};

class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return _Sub(
        'Dil / Language',
        (context) => [
              for (final e in languages.entries)
                RadioListTile<String>(
                  title: Text(e.value),
                  value: e.key,
                  groupValue: s.lang,
                  onChanged: (v) => s.setLang(v!),
                ),
            ]);
  }
}

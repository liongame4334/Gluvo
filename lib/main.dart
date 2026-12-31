import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'alerts.dart';
import 'app_icon.dart';
import 'algorithm.dart';
import 'home_page.dart';
import 'insulin.dart';
import 'l10n.dart';
import 'motion.dart';
import 'live_activity.dart';
import 'midnight.dart';
import 'onboarding.dart';
import 'sensor_page.dart';
import 'sensor_service.dart';
import 'settings_page.dart';
import 'stats_page.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  await ReadingStore.instance.load();
  try {
    await Alerts.instance.init();
  } catch (e) {
    debugPrint('Bildirim başlatılamadı: $e');
  }
  // Güncelleme yapan eski kullanıcıya sihirbaz gösterilmez.
  final s = AppSettings.instance;
  if (!s.prefs.containsKey('onboarding_done') &&
      (s.mac.isNotEmpty || s.nsUrl.isNotEmpty || ReadingStore.instance.keys.isNotEmpty)) {
    s.setBool('onboarding_done', true);
  }
  Algorithm.instance.update(); // arka planda hesaplar
  SensorService.instance.init();
  s.addListener(syncAppIcon);
  runApp(const JugglucoApp());
}

class JugglucoApp extends StatelessWidget {
  const JugglucoApp({super.key});

  ThemeData _theme(Brightness b) => AppSettings.instance.midnight
      ? midnightTheme()
      : ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor:
            b == Brightness.dark ? const Color(0xFF101114) : null,
        colorScheme: ColorScheme.fromSeed(
            seedColor: AppSettings.colors[AppSettings.instance.colorIndex],
            brightness: b),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (_, __) => MaterialApp(
        title: 'Gluvo',
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: AppSettings.instance.themeMode,
        home: AppSettings.instance.prefs.getBool('onboarding_done') == true
            ? const HomeShell()
            : const OnboardingPage(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int tab = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LiveActivity.update();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Kilit ekranı göstergesi yalnızca uygulama öndeyken başlatılabilir.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SensorService.instance.resume();
      LiveActivity.update();
      Insulin.instance.sync();
      syncAppIcon();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (_, __) {
        final midnight = AppSettings.instance.midnight;
        final tabs = [
          (Icons.bar_chart, tr('İstatistikler')),
          (Icons.show_chart, tr('Ana sayfa')),
          (Icons.sensors, tr('Sensör')),
          (Icons.settings, tr('Ayarlar')),
        ];
        void select(int i) => setState(() => tab = i);
        final scaffold = Scaffold(
          // Gece Mavisi'nde arkadaki geçişli zemin görünsün.
          backgroundColor: midnight ? Colors.transparent : null,
          body: SafeArea(
            child: Replay(trigger: tab, child: IndexedStack(
                key: ValueKey(AppSettings.instance.lang),
                index: tab,
                children: [
                  StatsPage(active: tab == 0),
                  HomePage(),
                  SensorPage(),
                  SettingsPage(),
                ])),
          ),
          bottomNavigationBar: midnight
              ? MidnightNavBar(selected: tab, onSelected: select, items: tabs)
              : NavigationBar(
                  selectedIndex: tab,
                  onDestinationSelected: select,
                  destinations: [
                    for (final (i, (icon, label)) in tabs.indexed)
                      NavigationDestination(
                          icon: TabIcon(i, selected: i == tab, child: Icon(icon)),
                          label: label),
                  ],
                ),
        );
        // Telefon açık moddayken de durum çubuğu yazıları okunsun.
        return midnight
            ? AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: MidnightBackground(child: scaffold))
            : scaffold;
      },
    );
  }
}

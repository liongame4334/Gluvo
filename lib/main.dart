import 'package:flutter/material.dart';

import 'alerts.dart';
import 'algorithm.dart';
import 'home_page.dart';
import 'insulin.dart';
import 'l10n.dart';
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
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (_, __) => Scaffold(
      body: SafeArea(
        child: IndexedStack(
            key: ValueKey(AppSettings.instance.lang),
            index: tab,
            children: [
          StatsPage(active: tab == 0),
          HomePage(),
          SensorPage(),
          SettingsPage(),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.bar_chart), label: tr('İstatistikler')),
          NavigationDestination(icon: const Icon(Icons.show_chart), label: tr('Ana sayfa')),
          NavigationDestination(icon: const Icon(Icons.sensors), label: tr('Sensör')),
          NavigationDestination(icon: const Icon(Icons.settings), label: tr('Ayarlar')),
        ],
      ),
    ),
    );
  }
}

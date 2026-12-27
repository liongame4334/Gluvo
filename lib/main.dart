import 'package:flutter/material.dart';

import 'alerts.dart';
import 'algorithm.dart';
import 'home_page.dart';
import 'sensor_page.dart';
import 'sensor_service.dart';
import 'settings_page.dart';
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
  Algorithm.instance.update(); // arka planda hesaplar
  SensorService.instance.init();
  runApp(const JugglucoApp());
}

class JugglucoApp extends StatelessWidget {
  const JugglucoApp({super.key});

  ThemeData _theme(Brightness b) => ThemeData(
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
        title: 'Juggluco4iOS',
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: AppSettings.instance.themeMode,
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 1;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: tab, children: const [
          Center(child: Text('TIR istatistikleri 4. bölümde eklenecek')),
          HomePage(),
          SensorPage(),
          SettingsPage(),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'TIR'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Ana ekran'),
          NavigationDestination(icon: Icon(Icons.sensors), label: 'Sensör'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Ayarlar'),
        ],
      ),
    );
  }
}

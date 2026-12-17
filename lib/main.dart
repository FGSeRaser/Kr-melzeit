// Krümelzeit – das Baby-Tagebuch für Eltern
// Von FGSeRaser · https://github.com/FGSeRaser

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'notifications.dart';
import 'screens/appointments.dart';
import 'screens/history.dart';
import 'screens/home.dart';
import 'screens/onboarding.dart';
import 'screens/roadmap.dart';
import 'screens/settings.dart';
import 'store.dart';
import 'sync.dart';
import 'theme.dart';
import 'updater.dart';

// ignore: unused_element
AppLifecycleListener? _lifecycle;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStore.instance.load();
  AppStore.instance.attachSync();
  await Notifier.init();
  await SyncService.instance.load();
  runApp(const KruemelzeitApp());
  // Nach Updates schauen: beim Start und wenn die App wieder geöffnet wird (max. alle 6 Std)
  Updater.instance.check(silent: true);
  _lifecycle = AppLifecycleListener(
    onResume: () => Updater.instance.check(silent: true, onlyIfStale: true),
  );
}

class KruemelzeitApp extends StatelessWidget {
  const KruemelzeitApp({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'Krümelzeit',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: store.settings.themeMode,
        locale: const Locale('de', 'DE'),
        supportedLocales: const [Locale('de', 'DE')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: store.baby == null ? const OnboardingScreen() : const MainShell(),
      ),
    );
  }
}

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  static const _pages = [
    HomeScreen(),
    HistoryScreen(),
    AppointmentsScreen(),
    RoadmapScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppStore.tab,
      builder: (context, index, _) => Scaffold(
        body: SafeArea(child: IndexedStack(index: index, children: _pages)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => AppStore.tab.value = i,
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Heute'),
            NavigationDestination(
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart_rounded),
                label: 'Verlauf'),
            NavigationDestination(
                icon: Icon(Icons.event_outlined),
                selectedIcon: Icon(Icons.event_rounded),
                label: 'Termine'),
            NavigationDestination(
                icon: Icon(Icons.spa_outlined),
                selectedIcon: Icon(Icons.spa_rounded),
                label: 'Entwicklung'),
            NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Mehr'),
          ],
        ),
      ),
    );
  }
}

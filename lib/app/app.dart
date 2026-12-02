import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../core/ui.dart';
import '../features/onboarding/onboarding.dart';
import '../features/preparation/prep_pages.dart';
import '../features/profile/profile_page.dart';
import '../features/running/run_pages.dart';
import '../features/training/workout_page.dart';
import 'home.dart';
import 'model.dart';
import 'progress.dart';
import 'scope.dart';

class VardiApp extends StatelessWidget {
  const VardiApp({super.key, required this.model});
  final AppModel model;
  @override
  Widget build(BuildContext context) => VardiScope(
    model: model,
    child: ListenableBuilder(
      listenable: model,
      builder: (c, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'VARDI',
        locale: Locale(model.locale),
        localizationsDelegates: const [
          CopyDelegate(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: const [
          Locale('en', 'IN'),
          Locale('hi', 'IN'),
          Locale('mr', 'IN'),
        ],
        theme: vardiTheme(Brightness.light, model.locale),
        darkTheme: vardiTheme(Brightness.dark, model.locale),
        themeMode: switch (model.theme) {
          'dark' => ThemeMode.dark,
          'light' => ThemeMode.light,
          _ => ThemeMode.system,
        },
        onGenerateRoute: (settings) {
          final path = Uri.tryParse(settings.name ?? '')?.path ?? '';
          if (model.candidate == null) return null;
          final page = switch (path) {
            '/train/run' || '/run' => const RunPage(),
            '/prepare/calendar' || '/calendar' => const CalendarPage(),
            '/prepare/practice' || '/practice' => const PracticePicker(),
            _ => null,
          };
          return page == null
              ? null
              : MaterialPageRoute(settings: settings, builder: (c) => page);
        },
        home: const VardiShell(),
      ),
    ),
  );
}

class VardiShell extends StatefulWidget {
  const VardiShell({super.key});
  @override
  State<VardiShell> createState() => _ShellState();
}

class _ShellState extends State<VardiShell> {
  static const destinations = [
    ('Home', Icons.home_outlined, Icons.home_rounded),
    ('Train', Icons.fitness_center_outlined, Icons.fitness_center_rounded),
    ('Prepare', Icons.layers_outlined, Icons.layers_rounded),
    ('Progress', Icons.show_chart, Icons.insights),
    ('Profile', Icons.person_outline, Icons.person_rounded),
  ];
  final previous = <int>[];
  int? tab;
  String? profileRevision;
  DateTime? lastBack;

  void select(BuildContext c, int value, {bool remember = true}) {
    final app = VardiScope.read(c), from = tab ?? app.tab;
    if (from == value) return;
    lastBack = null;
    if (remember) previous.add(from);
    setState(() => tab = value);
    unawaited(app.setting('tab', value));
  }

  void back(BuildContext c, int current) {
    final now = DateTime.now();
    if (current != 0) {
      select(
        c,
        previous.isNotEmpty ? previous.removeLast() : 0,
        remember: false,
      );
      return;
    }
    if (lastBack != null &&
        now.difference(lastBack!) < const Duration(seconds: 2)) {
      unawaited(SystemNavigator.pop());
      return;
    }
    previous.clear();
    lastBack = now;
    message(c, 'Press Back again to leave Vardi');
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), p = app.candidate;
    if (p == null)
      return OnboardingPage(onBackup: () => openPage(c, const BackupPage()));
    var current = tab ?? app.tab;
    if (profileRevision != null && profileRevision != p.revision) {
      current = 0;
      tab = 0;
      previous.clear();
    }
    profileRevision = p.revision;
    final pages = [
      HomePage(showTraining: () => select(c, 1)),
      const TrainPage(),
      const PreparePage(),
      const ProgressPage(),
      const ProfilePage(),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back(c, current);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Brand(),
          actions: [
            IconButton(
              tooltip: tr(c, 'Interval timer'),
              onPressed: () => openPage(c, const IntervalPage()),
              icon: const Icon(Icons.timer_outlined),
            ),
            IconButton(
              tooltip: tr(c, 'Profile'),
              onPressed: () => select(c, 4),
              icon: const Icon(Icons.account_circle_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: AnimatedSwitcher(
            duration: c.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 190),
            switchInCurve: Curves.easeOutCubic,
            child: KeyedSubtree(key: ValueKey(current), child: pages[current]),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: current,
          onDestinationSelected: (i) => select(c, i),
          animationDuration: c.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          destinations: [
            for (final (label, icon, active) in destinations)
              NavigationDestination(
                icon: Icon(icon),
                selectedIcon: Icon(active, color: c.colors.secondary),
                label: tr(c, label),
              ),
          ],
        ),
      ),
    );
  }
}

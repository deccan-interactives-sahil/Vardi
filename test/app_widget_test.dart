import 'dart:io';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vardi/app/app.dart';
import 'package:vardi/app/model.dart';
import 'package:vardi/core/catalog.dart';
import 'package:vardi/core/repository.dart';
import 'package:vardi/core/platform.dart';
import 'package:vardi/features/preparation/exams.dart';
import 'package:vardi/features/running/track.dart';

class _BlockingRepository extends MemoryRepository {
  Completer<void>? runWrite;
  int checkpoints = 0;

  @override
  Future<void> apply({
    List<Record> write = const [],
    List<(String, String)> delete = const [],
  }) async {
    if (write.any((row) => row.key == 'draft/run')) {
      checkpoints++;
      await runWrite?.future;
    }
    await super.apply(write: write, delete: delete);
  }
}

Future<void> captureFrame(
  WidgetTester tester,
  GlobalKey capture,
  String name,
) async {
  if (!const bool.fromEnvironment('VARDI_CAPTURE')) return;
  await tester.runAsync(() async {
    final frame =
        capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await frame.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await Directory('build/previews').create(recursive: true);
    await File(
      'build/previews/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async {
    catalog = await Catalog.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    for (final (family, path) in [
      ('Manrope', 'assets/fonts/Manrope.ttf'),
      ('NotoDevanagari', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      final loader = FontLoader(family)..addFont(rootBundle.load(path));
      await loader.load();
    }
  });
  Future<AppModel> model({
    bool profile = true,
    DateTime Function()? clock,
  }) async {
    final store = MemoryRepository();
    await store.apply(
      write: [
        const Record('meta', 'theme', {'value': 'dark'}),
      ],
    );
    final app = AppModel(
      catalog,
      store,
      clock: clock ?? () => DateTime.utc(2026, 11, 30, 8),
    );
    await app.load();
    if (profile)
      await app.saveCandidate(
        const Candidate(track: 'mahapolice', post: '', sex: 'F', name: 'Aditi'),
      );
    return app;
  }

  void handset(WidgetTester t, {double width = 393, double scale = 1}) {
    t.view.physicalSize = Size(width, 852);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('Home starts an actual workout and Back saves it paused', (
    tester,
  ) async {
    handset(tester, width: 360);
    final app = (await tester.runAsync(model))!;
    await tester.pumpWidget(VardiApp(model: app));
    await tester.pumpAndSettle();
    expect(find.text('Ready, Aditi?'), findsOneWidget);
    await tester.ensureVisible(find.text('Start workout'));
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();
    expect(find.text('Guided workout'), findsOneWidget);
    expect(find.text('Warm up'), findsOneWidget);
    expect(app.data('draft', 'workout'), isNotEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Resume workout'), findsOneWidget);
  });
  testWidgets('force selection and personal inputs at 320 px and larger type', (
    tester,
  ) async {
    handset(tester, width: 320, scale: 1.35);
    final app = (await tester.runAsync(() => model(profile: false)))!;
    await tester.pumpWidget(VardiApp(model: app));
    await tester.pumpAndSettle();
    expect(find.text('Choose your recruitment track'), findsOneWidget);
    await tester.tap(find.text('Army Agniveer'));
    await tester.pumpAndSettle();
    expect(find.text('Your entry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'dashboard previews and Marathi localisation fit Android phone sizes',
    (tester) async {
      handset(tester);
      final app = (await tester.runAsync(model))!;
      final capture = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: capture,
          child: VardiApp(model: app),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> render(String name) => captureFrame(tester, capture, name);

      await render('Home');
      await tester.tap(find.text('Start workout'));
      await tester.pumpAndSettle();
      await render('Workout');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('GPS run'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS run'));
      await tester.pumpAndSettle();
      await render('Run-Setup');
      await tester.pageBack();
      await tester.pumpAndSettle();
      final messenger = tester.binding.defaultBinaryMessenger;
      const location = MethodChannel('com.vardi.fitness/location');
      messenger.setMockMethodCallHandler(location, (_) async => null);
      messenger.setMockMethodCallHandler(
        Device.channel,
        (call) async => call.method == 'startRun' ? true : null,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(location, null);
        messenger.setMockMethodCallHandler(Device.channel, null);
      });
      final r = RunSession(
        '19',
        app.clock(),
        'Benchmark',
        1600,
        330,
        RunTrack(
          splitLength: 400,
          metres: 1240,
          moving: 302,
          splits: [
            {'metres': 400, 'seconds': 103},
            {'metres': 400, 'seconds': 101},
            {'metres': 400, 'seconds': 98},
          ],
          points: [
            for (var i = 0; i < 74; i++)
              {
                'la': 19 + .00052 * math.sin(2 * math.pi * i / 78 + 1.15),
                'lo': 72 + .00105 * math.cos(2 * math.pi * i / 78 + 1.15),
                'spd': 16 + 5.5 * math.cos(4 * math.pi * i / 74),
              },
          ],
        ),
      )..saved = 308;
      await app.store('draft', 'run', r.checkpoint());
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 360));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Resume your run'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume your run'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Resume'));
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      await messenger.handlePlatformMessage(
        location.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'id': '19',
          't': app.clock().millisecondsSinceEpoch + 100,
          'clock': app.clock().millisecondsSinceEpoch + 100,
          'a': 4,
          'speed': 3.9,
          'la': 19 + .00052 * math.sin(2 * math.pi * 74 / 78 + 1.15),
          'lo': 72 + .00105 * math.cos(2 * math.pi * 74 / 78 + 1.15),
        }),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('± 4 m'), findsOneWidget);
      await render('Run');
      await tester.tap(find.byTooltip('Lock controls'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Finish run'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Unlock controls'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish run'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
      await tester.pumpAndSettle();
      await render('Saved-Run');
      await tester.ensureVisible(find.byTooltip('Expand route'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Expand route'));
      await tester.pumpAndSettle();
      expect(find.text('Route viewer'), findsOneWidget);
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.tap(find.byTooltip('Fit route'));
      await render('Route-Viewer');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Written practice'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Written practice'));
      await tester.pumpAndSettle();
      await render('Written-Preparation');
      await tester.ensureVisible(find.text('Free sample'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Free sample'));
      await tester.pumpAndSettle();
      expect(find.text('Question 1 / 3'), findsOneWidget);
      await tester.tap(find.text('A.  Article 14'));
      await tester.pumpAndSettle();
      await render('Exam');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await app.setting('theme', 'light');
      await app.setting('language', 'mr');
      await tester.pumpAndSettle();
      expect(find.text('तयार आहात, Aditi?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('expired practice restores and auto-submits one result', (
    tester,
  ) async {
    handset(tester, width: 360);
    var now = DateTime.utc(2026, 11, 30, 8);
    final app = (await tester.runAsync(() => model(clock: () => now)))!;
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: VardiApp(model: app),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Written practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Written practice'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Free sample'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Free sample'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^A\. ')).first);
    await tester.pumpAndSettle();
    expect(object(app.data('draft', 'exam')['answers']), hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    now = now.add(const Duration(minutes: 4));
    await tester.ensureVisible(find.text('Resume practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume practice'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Practice results'), findsWidgets);
    expect(app.records('exam'), hasLength(1));
    expect(object(app.records('exam').single.data['answers']), hasLength(1));
    expect(app.data('draft', 'exam'), isEmpty);
    expect(find.text('Practice results'), findsWidgets);
    await captureFrame(tester, capture, 'Sample-Results');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Free sample'), findsNothing);
    expect(find.text('Free sample completed'), findsOneWidget);
    await tester.ensureVisible(find.text('Review answers'));
    await tester.pumpAndSettle();
    await captureFrame(tester, capture, 'Written-Completed-Sample');
    await tester.tap(find.text('Review answers'));
    await tester.pumpAndSettle();
    expect(find.text('Practice results'), findsWidgets);
    expect(app.data('draft', 'exam'), isEmpty);
    expect(app.records('exam'), hasLength(1));
  });
  testWidgets(
    'rapid GPS start waits for one saved draft and one native start',
    (tester) async {
      handset(tester, width: 360);
      final store = _BlockingRepository();
      final app = AppModel(
        catalog,
        store,
        clock: () => DateTime.utc(2026, 11, 30, 8),
      );
      await tester.runAsync(() async {
        await app.load();
        await app.saveCandidate(const Candidate());
        await app.setting('locationDisclosure', true);
      });
      final messenger = tester.binding.defaultBinaryMessenger;
      const location = MethodChannel('com.vardi.fitness/location');
      var starts = 0;
      messenger.setMockMethodCallHandler(location, (_) async => null);
      messenger.setMockMethodCallHandler(Device.channel, (call) async {
        if (call.method != 'startRun') return null;
        starts++;
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(location, null);
        messenger.setMockMethodCallHandler(Device.channel, null);
      });
      await tester.pumpWidget(VardiApp(model: app));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('GPS run'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS run'));
      await tester.pumpAndSettle();
      final start = find.text('Start GPS run');
      await tester.ensureVisible(start);
      await tester.pumpAndSettle();
      store.runWrite = Completer<void>();
      await tester.tap(start);
      await tester.tap(start);
      await tester.pump();
      expect(store.checkpoints, 1);
      expect(starts, 0);
      store.runWrite!.complete();
      await tester.pumpAndSettle();
      expect(starts, 1);
      expect(app.data('draft', 'run')['activeFrom'], isNotNull);
      expect(store.checkpoints, 2);
      expect(find.text('Pause'), findsOneWidget);
    },
  );

  testWidgets('major tab and preparation screens render and navigate', (
    tester,
  ) async {
    handset(tester);
    final app = (await tester.runAsync(model))!;
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: VardiApp(model: app),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tab(String name) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(name),
        ),
      );
      await tester.pumpAndSettle();
      await captureFrame(tester, capture, name);
    }

    Future<void> open(String label, String preview) async {
      final tile = find.text(label).first;
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await captureFrame(tester, capture, preview);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await tab('Train');
    await tab('Prepare');
    await open('Recruitment standards', 'Standards');
    await open('Recruitment calendar', 'Calendar');
    await open('Document checklist', 'Checklist');
    await tab('Train');
    await open('Physical Test Lab', 'Physical-Lab');
    await tab('Progress');
    await tab('Profile');
    await open('Privacy and backup', 'Backup');
    expect(tester.takeException(), isNull);
  });

  testWidgets('guided test resumes with measurements and saves one snapshot', (
    tester,
  ) async {
    handset(tester, width: 360);
    final app = (await tester.runAsync(model))!;
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: VardiApp(model: app),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final item = find.text(label).last;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap('Physical Test Lab');
    await tap('Quick assessment');
    await captureFrame(tester, capture, 'Quick-Assessment');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Full test simulation');
    await tap('Begin practice events');
    final run = app.rules.run;
    final minutes = find.byKey(ValueKey('physical.${run.id}.minutes'));
    final seconds = find.byKey(ValueKey('physical.${run.id}'));
    await tester.enterText(minutes, '3');
    await tester.enterText(seconds, '59');
    await tester.pumpAndSettle();
    await captureFrame(tester, capture, 'Guided-Simulation');
    final key = 'physical/${app.rules.editionKey}';
    expect(object(app.data('draft', key)['values'])[run.id], 239);
    await tap('Next event');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Resume test simulation');
    expect(find.text('Event 2 of ${app.rules.events.length}'), findsOneWidget);
    for (var i = 2; i < app.rules.events.length; i++) {
      await tap('Next event');
    }
    await tap('Review assessment');
    expect(find.text('03:59'), findsOneWidget);
    final save = find.text('Save practice results');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    final position = tester.getCenter(save);
    await tester.tapAt(position);
    await tester.tapAt(position);
    await tester.pumpAndSettle();
    expect(app.records('assessment'), hasLength(1));
    expect(app.records('assessment').single.data['partial'], isTrue);
    expect(app.data('draft', key), isEmpty);
    expect(find.text('Assessment summary'), findsOneWidget);
    await captureFrame(tester, capture, 'Assessment-Summary');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sample asks before replacing a draft and paid practice leads', (
    tester,
  ) async {
    handset(tester, width: 320, scale: 1.35);
    final app = (await tester.runAsync(model))!;
    final now = app.clock();
    final draft = ExamClock(
      'other',
      'Daily practice',
      dailyQuestions(catalog, 'mahapolice', now),
      now,
      6,
    );
    await app.store('draft', 'exam', draft.toJson());
    await tester.pumpWidget(VardiApp(model: app));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final item = find.text(label).last;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap('Written practice');
    await tap('Free sample');
    expect(find.text('Another attempt is in progress'), findsOneWidget);
    await tap('Discard and start');
    expect(find.text('Discard attempt?'), findsOneWidget);
    await tap('Cancel');
    expect(app.data('draft', 'exam')['id'], 'other');
    await tap('Free sample');
    await tap('Resume existing attempt');
    expect(app.data('draft', 'exam')['id'], 'other');
    expect(find.text('Question 1 / 6'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Next').hitTestable(),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Free sample');
    await tap('Discard and start');
    await tap('Discard');
    expect(app.data('draft', 'exam')['attemptType'], 'free_sample');
    expect(find.text('Question 1 / 3'), findsOneWidget);
    await tap('Submit practice');
    await tap('Submit');
    expect(app.records('exam'), hasLength(1));
    expect(app.data('draft', 'exam'), isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    app.billing.owned['vardi_force_mahapolice'] = DateTime.now();
    await app.setting('theme', 'light');
    await app.setting('language', 'hi');
    await tester.pumpAndSettle();
    expect(app.paid, isTrue);
    expect(find.text('मुफ़्त नमूना'), findsNothing);
    expect(find.text('मुफ़्त नमूना पूरा हुआ'), findsOneWidget);
    expect(find.text('विषय के अनुसार अभ्यास'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/model.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/repository.dart';
import '../../core/ui.dart';
import 'track.dart';
import 'route_geometry.dart';

class RunPage extends StatefulWidget {
  const RunPage({super.key, this.benchmarkMetres});
  final double? benchmarkMetres;
  @override
  State<RunPage> createState() => _RunState();
}

class _RunState extends State<RunPage> with WidgetsBindingObserver {
  late final AppModel app;
  late final TextEditingController target;
  final targetTime = TextEditingController();
  String mode = 'Easy';
  IntervalPreset interval = IntervalPreset.options.first;
  (IntervalPhase, int)? lastInterval;
  int split = 400;
  bool busy = false, loaded = false;
  RunSession? run;
  Timer? ticker;
  StreamSubscription<Json>? locationStream;
  int persisted = 0;
  bool signalError = false, controlsLocked = false;
  Future<void> pendingCheckpoint = Future.value();
  DateTime? timelineOrigin;
  final timeline = Stopwatch();

  DateTime sessionNow() => timelineOrigin?.add(timeline.elapsed) ?? app.clock();

  @override
  void initState() {
    super.initState();
    app = VardiScope.read(context);
    if (widget.benchmarkMetres != null) mode = 'Benchmark';
    target = TextEditingController(
      text: ((widget.benchmarkMetres ?? app.rules.run.metres ?? 1600) / 1000)
          .toString(),
    );
    targetTime.text = (app.rules.run.conditioning?.round() ?? 0).toString();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => restore());
    ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (run?.active == true && mounted) {
        if (!busy && sessionNow().millisecondsSinceEpoch - persisted > 8000) {
          unawaited(saveCheckpoint());
        }
        checkInterval();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    unawaited(locationStream?.cancel());
    target.dispose();
    targetTime.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && run != null && !busy)
      unawaited(saveCheckpoint());
    if (state == AppLifecycleState.resumed && run?.active == true) {
      checkInterval(announce: false);
      unawaited(replay());
    }
  }

  void checkInterval({bool announce = true}) {
    final r = run;
    if (r == null) return;
    final phase = r.interval?.at(r.elapsed(sessionNow()));
    if (phase == null) return;
    final marker = (phase.phase, phase.round);
    if (marker == lastInterval) return;
    lastInterval = marker;
    if (!announce ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    unawaited(HapticFeedback.selectionClick());
    if (app.voice) {
      unawaited(
        app.device.speak(tr(context, intervalLabel(phase.phase)), app.locale),
      );
    }
  }

  Future<void> checkpoint() {
    final data = run;
    if (data == null) return pendingCheckpoint;
    persisted = sessionNow().millisecondsSinceEpoch;
    final snapshot = data.checkpoint();
    final write = pendingCheckpoint.then(
      (_) => app.store('draft', 'run', snapshot),
    );
    pendingCheckpoint = write.then(
      (_) {},
      onError: (Object _) {
        if (mounted)
          message(context, 'The run recovery snapshot could not be saved.');
      },
    );
    return write;
  }

  Future<void> saveCheckpoint() async {
    try {
      await checkpoint();
    } catch (_) {
      // The user has already been notified about the failed snapshot.
    }
  }

  Future<void> replay({DateTime? until}) async {
    final r = run;
    if (r == null || !r.active) return;
    try {
      for (final raw in await app.device.spool(r.id)) {
        if (until == null ||
            (number(raw['t']) ?? 0) <= until.millisecondsSinceEpoch) {
          r.ingest(raw, sessionNow());
        }
      }
      if (mounted) setState(() {});
    } on PlatformException {
      /* A native journal may be unavailable after a storage failure. */
    } on MissingPluginException {
      /* Tests can use manual logging. */
    }
  }

  Future<void> restore() async {
    final data = app.data('draft', 'run');
    if (data.isNotEmpty) {
      try {
        run = RunSession.restore(data);
        if (app.data('run', run!.id).isNotEmpty) {
          await app.remove('draft', 'run');
          run = null;
        } else if (run!.active) {
          await replay();
          final latest = run!.track.latest;
          final until = math.max(run!.activeFrom!, latest ?? run!.activeFrom!);
          run!.pause(DateTime.fromMillisecondsSinceEpoch(until));
          try {
            await app.device.pauseRun(run!.id);
          } catch (_) {}
          await saveCheckpoint();
        }
      } catch (_) {
        run = null;
        if (mounted)
          message(context, 'This run snapshot could not be recovered.');
      }
    }
    if (mounted) setState(() => loaded = true);
  }

  void received(Json data) {
    final r = run;
    if (r == null || !r.active || data['id'] != r.id || !mounted) return;
    if (data['error'] != null) {
      setState(() {
        signalError = true;
        controlsLocked = false;
      });
      unawaited(pause());
      return;
    }
    final count = r.track.splits.length;
    final captured = number(data['clock'])?.toInt();
    if (captured != null && captured > sessionNow().millisecondsSinceEpoch) {
      timelineOrigin = DateTime.fromMillisecondsSinceEpoch(captured);
      timeline.reset();
    }
    r.ingest(data, sessionNow());
    if (r.track.splits.length > count) {
      unawaited(HapticFeedback.selectionClick());
      if (app.voice)
        unawaited(
          app.device.speak(
            tr(context, 'Split {count} complete', {
              'count': r.track.splits.length,
            }),
            app.locale,
          ),
        );
    }
    setState(() {});
  }

  Future<void> begin() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (run == null) {
        final km = double.tryParse(target.text),
            seconds = int.tryParse(targetTime.text);
        if (km == null ||
            !km.isFinite ||
            km < .1 ||
            km > 100 ||
            seconds == null ||
            seconds < 0 ||
            seconds > 86400) {
          message(
            context,
            'Enter a distance from 0.1 to 100 km and a valid time.',
          );
          return;
        }
        if (app.data('meta', 'locationDisclosure')['value'] != true) {
          if (!await confirmAction(
            context,
            'Record your location?',
            'Vardi uses precise location to record your route. Tracking continues during a run with the screen locked. Pause or finish to stop recording.',
            'Continue',
          ))
            return;
          if (!mounted) return;
          await app.setting('locationDisclosure', true);
        }
        final now = app.clock();
        lastInterval = null;
        run = RunSession(
          now.microsecondsSinceEpoch.toString(),
          now,
          mode,
          km * 1000,
          seconds,
          RunTrack(splitLength: split),
          interval: interval,
        );
      }
      final current = run!;
      // Reserve the local draft before Android can start collecting fixes.
      await checkpoint();
      if (!mounted) return;
      locationStream ??= app.device.fixes.listen(
        received,
        onError: (Object _) {
          if (mounted) setState(() => signalError = true);
        },
      );
      final started = await app.device.startRun(current.id);
      if (!mounted) {
        if (started) await app.device.pauseRun(current.id);
        return;
      }
      if (!started) {
        signalError = true;
        message(
          context,
          'Allow precise location and turn on device location to start GPS.',
        );
        return;
      }
      signalError = false;
      timelineOrigin = app.clock();
      timeline
        ..reset()
        ..start();
      current.resume(timelineOrigin!);
      try {
        await checkpoint();
      } catch (_) {
        await app.device.pauseRun(current.id);
        current.pause(sessionNow());
        timeline.stop();
        timelineOrigin = null;
        return;
      }
      checkInterval();
      if (signalError && mounted) await stopTracking(current);
    } catch (_) {
      if (mounted) {
        signalError = true;
        message(context, 'GPS is unavailable. You can log a run manually.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> stopTracking(RunSession current) async {
    final until = sessionNow();
    await app.device.pauseRun(current.id);
    await replay(until: until);
    current.pause(until);
    timeline.stop();
    timelineOrigin = null;
    controlsLocked = false;
  }

  Future<void> pause() async {
    final r = run;
    if (r == null || !r.active || busy) return;
    setState(() => busy = true);
    try {
      await stopTracking(r);
      await saveCheckpoint();
    } catch (_) {
      if (mounted) message(context, 'GPS could not pause. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> end({bool discard = false}) async {
    final r = run;
    if (r == null || busy) return;
    if (!await confirmAction(
      context,
      discard ? 'Discard this run?' : 'Finish this run?',
      discard
          ? 'This session will be removed.'
          : 'Save your route and results to run history.',
      discard ? 'Discard' : 'Finish',
    ))
      return;
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      final now = sessionNow();
      if (r.active) await stopTracking(r);
      await pendingCheckpoint;
      final save = !discard && r.track.metres >= 5;
      if (!save && !discard) {
        await saveCheckpoint();
        if (mounted)
          message(
            context,
            'No reliable distance yet. Resume, discard, or log the run manually.',
          );
        return;
      }
      await app.change(
        write: save
            ? [
                Record('run', r.id, r.result(now)),
                Record('route', r.id, {'points': r.track.points}),
              ]
            : [],
        delete: [('draft', 'run')],
      );
      try {
        await app.device.finishRun(r.id);
      } catch (_) {}
      if (!mounted) return;
      setState(() => run = null);
      if (save && widget.benchmarkMetres != null) {
        Navigator.pop(context, r.result(now));
      } else if (save) {
        await openPage(context, RunDetail(id: r.id));
      }
    } catch (_) {
      if (mounted)
        message(context, 'Vardi could not save your run. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final r = run;
    return PopScope(
      canPop: !busy && !controlsLocked,
      onPopInvokedWithResult: (ok, _) {
        if (ok && r != null) unawaited(saveCheckpoint());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            r == null
                ? tr(c, 'GPS run')
                : tr(c, '{mode} run', {'mode': tr(c, r.mode)}),
          ),
          actions: [
            if (r?.active == true)
              IconButton(
                tooltip: tr(
                  c,
                  controlsLocked ? 'Unlock controls' : 'Lock controls',
                ),
                isSelected: controlsLocked,
                icon: const Icon(Icons.lock_open_outlined),
                selectedIcon: const Icon(Icons.lock_outline),
                onPressed: busy
                    ? null
                    : () {
                        setState(() => controlsLocked = !controlsLocked);
                        unawaited(HapticFeedback.selectionClick());
                      },
              ),
            IconButton(
              tooltip: tr(c, 'Run history'),
              icon: const Icon(Icons.history_rounded),
              onPressed: controlsLocked
                  ? null
                  : () => openPage(c, const RunHistory()),
            ),
          ],
        ),
        bottomNavigationBar: r == null || !loaded ? null : runControls(c, r),
        body: SafeArea(
          top: false,
          child: !loaded
              ? const Center(child: CircularProgressIndicator())
              : r == null
              ? setup(c)
              : active(c, r),
        ),
      ),
    );
  }

  Widget setup(BuildContext c) => PageBody(
    children: [
      const PageTitle('Run navigator', 'Record distance, pace and route.'),
      Panel(
        color: c.colors.surfaceContainerLow,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr(c, 'Run mode'), style: c.type.titleMedium),
            space(8),
            Wrap(
              spacing: 8,
              children: [
                for (final value in ['Easy', 'Benchmark', 'Interval'])
                  ChoiceChip(
                    label: Text(tr(c, value)),
                    selected: mode == value,
                    onSelected: (_) => setState(() => mode = value),
                  ),
              ],
            ),
            if (mode == 'Interval') ...[
              space(10),
              DropdownButtonFormField<IntervalPreset>(
                initialValue: interval,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: tr(c, 'Interval preset'),
                ),
                items: [
                  for (final p in IntervalPreset.options)
                    DropdownMenuItem(
                      value: p,
                      child: Text(
                        tr(c, '{sets} rounds · {work}s / {rest}s', {
                          'sets': p.rounds,
                          'work': p.work,
                          'rest': p.recovery,
                        }),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => interval = value);
                },
              ),
            ],
            space(12),
            TextField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: tr(c, 'Target distance (km)'),
              ),
            ),
            space(10),
            TextField(
              controller: targetTime,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr(c, 'Target time (seconds)'),
                helperText: tr(c, 'Use 0 for no time goal'),
              ),
            ),
            space(10),
            DropdownButtonFormField<int>(
              initialValue: split,
              decoration: InputDecoration(labelText: tr(c, 'Split distance')),
              items: [
                for (final d in [100, 400, 500, 1000])
                  DropdownMenuItem(
                    value: d,
                    child: Text(d == 1000 ? '1 km' : '$d m'),
                  ),
              ],
              onChanged: (d) {
                if (d != null) setState(() => split = d);
              },
            ),
          ],
        ),
      ),
      space(),
      FilledButton.icon(
        onPressed: busy ? null : begin,
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text(tr(c, 'Start GPS run')),
      ),
      TextButton(
        onPressed: () => openPage(c, const ManualRun()),
        child: Text(tr(c, 'Log a run manually')),
      ),
      space(4),
      const RouteMap(points: [], height: 175),
      space(10),
      Text(
        tr(
          c,
          'A phone GPS fix has a margin of error. Time short sprints separately.',
        ),
        style: c.type.bodySmall?.copyWith(color: c.colors.onSurfaceVariant),
      ),
    ],
  );

  Widget runControls(BuildContext c, RunSession r) => SafeArea(
    top: false,
    child: Material(
      color: c.colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy || controlsLocked
                    ? null
                    : () => r.active ? pause() : begin(),
                icon: Icon(
                  r.active ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(tr(c, r.active ? 'Pause' : 'Resume')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: busy || controlsLocked ? null : () => end(),
                child: Text(tr(c, 'Finish run')),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget active(BuildContext c, RunSession r) {
    final q = r.track;
    final seconds = r.elapsed(sessionNow());
    final stale =
        q.latest != null &&
        sessionNow().millisecondsSinceEpoch - q.latest! > 15000;
    final status = signalError
        ? 'Location unavailable'
        : r.active
        ? (stale ? 'Searching' : q.quality)
        : (r.recovered ? 'Run recovered · paused' : 'Paused');
    final km = (q.metres / 1000).toStringAsFixed(2);
    final comparison =
        r.targetSeconds > 0 && r.targetMetres > 0 && q.metres > 10
        ? seconds - r.targetSeconds * q.metres / r.targetMetres
        : null;
    final target = r.targetMetres;
    final left = math.max(0, target - q.metres);
    final usableSpeed = r.active && !stale ? q.speed : null;
    return PageBody(
      maxWidth: 600,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (r.interval case final preset?) ...[
          _IntervalStrip(preset: preset, seconds: seconds, paused: !r.active),
          space(8),
        ],
        Panel(
          padding: const EdgeInsets.all(12),
          color: c.colors.surfaceContainerLow,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Icon(
                    Icons.sensors_rounded,
                    color: c.colors.secondary,
                    size: 16,
                  ),
                  Text(tr(c, status), style: c.type.labelMedium),
                  Text(
                    q.accuracy == null || stale
                        ? '± — m'
                        : '± ${q.accuracy!.round()} m',
                    style: c.type.labelMedium,
                  ),
                ],
              ),
              space(6),
              Text(
                tr(c, 'Distance · km'),
                textAlign: TextAlign.center,
                style: c.type.labelMedium?.copyWith(
                  color: c.colors.onSurfaceVariant,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  km,
                  style: numerals(
                    c.type.displaySmall,
                    size: 66,
                  ).copyWith(height: 1.04, letterSpacing: -2),
                ),
              ),
              Text(
                tr(c, '{distance} remaining', {
                  'distance': left >= 1000
                      ? '${(left / 1000).toStringAsFixed(2)} km'
                      : '${left.round()} m',
                }),
                textAlign: TextAlign.center,
                style: c.type.labelMedium,
              ),
              space(9),
              if (target > 0)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: (q.metres / target).clamp(0.0, 1.0),
                    semanticsLabel: tr(c, 'Target'),
                  ),
                ),
            ],
          ),
        ),
        space(8),
        for (final row in [
          [
            (elapsedText(seconds), 'Elapsed time'),
            (
              usableSpeed == null || usableSpeed < .3
                  ? '—'
                  : elapsedText(1000 / usableSpeed),
              'Pace (min/km)',
            ),
          ],
          [
            (
              seconds > 0 && q.metres > 0
                  ? (q.metres * 3.6 / seconds).toStringAsFixed(1)
                  : '—',
              'Avg speed (km/h)',
            ),
            (
              r.targetSeconds > 0 ? elapsedText(r.targetSeconds) : '—',
              'Target time',
            ),
          ],
        ]) ...[
          Row(
            children: [
              for (var i = 0; i < row.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Panel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        Text(
                          tr(c, row[i].$2),
                          style: c.type.labelMedium,
                          textAlign: TextAlign.center,
                        ),
                        Text(
                          row[i].$1,
                          style: numerals(c.type.headlineSmall),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          space(8),
        ],
        RouteMap(
          points: q.points,
          height: 220,
          title: 'Live route',
          easy: r.mode != 'Benchmark',
          paceTarget: r.targetSeconds > 0
              ? target / r.targetSeconds * 3.6
              : null,
        ),
        if (q.splits.lastOrNull case final split?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr(c, 'Latest split · {distance} m', {
                      'distance': q.splitLength,
                    }),
                  ),
                ),
                Text(
                  elapsedText(number(split['seconds']) ?? 0),
                  style: numerals(c.type.titleMedium),
                ),
              ],
            ),
          ),
        if (signalError)
          TextButton(
            onPressed: () => app.device.locationSettings(),
            child: Text(tr(c, 'Open location settings')),
          ),
        space(12),
        Panel(
          child: Wrap(
            spacing: 20,
            runSpacing: 10,
            children: [
              Metric(paceText(seconds, q.metres), 'Avg pace / km'),
              Metric(elapsedText(q.moving), 'Moving time'),
              Metric(
                seconds > 0 && q.metres > 0
                    ? '${(q.metres * 3.6 / seconds).toStringAsFixed(1)} km/h'
                    : '—',
                'Avg speed',
              ),
              if (comparison != null)
                Metric(
                  '${comparison >= 0 ? '+' : '−'}${elapsedText(comparison.abs())}',
                  'Time vs target',
                ),
            ],
          ),
        ),
        space(),
        SplitList(q.splits),
        TextButton(
          onPressed: busy || controlsLocked ? null : () => end(discard: true),
          child: Text(tr(c, 'Discard run')),
        ),
      ],
    );
  }
}

String intervalLabel(IntervalPhase phase) => switch (phase) {
  IntervalPhase.work => 'Work interval',
  IntervalPhase.recovery => 'Walk and recover',
  IntervalPhase.complete => 'Intervals complete',
};

class _IntervalStrip extends StatelessWidget {
  const _IntervalStrip({
    required this.preset,
    required this.seconds,
    required this.paused,
  });

  final IntervalPreset preset;
  final double seconds;
  final bool paused;

  @override
  Widget build(BuildContext c) {
    final phase = preset.at(seconds);
    final complete = phase.phase == IntervalPhase.complete;
    final recovery = phase.phase == IntervalPhase.recovery;
    final accent = recovery ? c.colors.secondary : c.colors.primary;
    final progress = complete
        ? 1.0
        : 1.0 - phase.remaining / (recovery ? preset.recovery : preset.work);
    return Panel(
      color: c.colors.surfaceContainerLow,
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                complete ? Icons.check_circle_outline : Icons.timer_outlined,
                color: accent,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(c, intervalLabel(phase.phase)),
                      style: c.type.titleMedium,
                    ),
                    Text(
                      tr(c, 'Round {round} of {total}', {
                        'round': phase.round,
                        'total': preset.rounds,
                      }),
                      style: c.type.bodySmall,
                    ),
                    if (paused && !complete)
                      Text(tr(c, 'Paused'), style: c.type.bodySmall),
                  ],
                ),
              ),
              if (!complete)
                Text(
                  elapsedText(phase.remaining),
                  style: numerals(c.type.titleLarge, color: accent),
                ),
            ],
          ),
          space(10),
          LinearProgressIndicator(
            value: progress,
            color: accent,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
    );
  }
}

class ManualRun extends StatefulWidget {
  const ManualRun({super.key});
  @override
  State<ManualRun> createState() => _ManualState();
}

class _ManualState extends State<ManualRun> {
  final form = GlobalKey<FormState>();
  final distance = TextEditingController(),
      mins = TextEditingController(),
      secs = TextEditingController();
  bool saving = false;
  @override
  void dispose() {
    distance.dispose();
    mins.dispose();
    secs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(tr(c, 'Manual run'))),
    body: Form(
      key: form,
      child: PageBody(
        children: [
          const PageTitle(
            'Log a run',
            'Save distance and time from a measured course or treadmill.',
          ),
          for (final (control, label, max, min) in [
            (distance, 'Distance (km)', 500, 0.01),
            (mins, 'Minutes', 1439, 0),
            (secs, 'Seconds', 59, 0),
          ]) ...[
            TextFormField(
              controller: control,
              keyboardType: TextInputType.numberWithOptions(
                decimal: control == distance,
              ),
              decoration: InputDecoration(labelText: tr(c, label)),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                return n == null ||
                        !n.isFinite ||
                        n < min ||
                        n > max ||
                        control != distance && n != n.round()
                    ? tr(c, 'Enter a valid measurement')
                    : null;
              },
            ),
            space(10),
          ],
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    if (form.currentState?.validate() != true) return;
                    final duration =
                        double.parse(mins.text).toInt() * 60 +
                        double.parse(secs.text).toInt();
                    if (duration <= 0) {
                      message(c, 'Enter a time greater than zero');
                      return;
                    }
                    setState(() => saving = true);
                    final app = VardiScope.read(c), at = app.clock();
                    try {
                      final id = at.microsecondsSinceEpoch.toString();
                      await app.store('run', id, {
                        'at': at.toIso8601String(),
                        'source': 'manual',
                        'mode': 'Easy',
                        'metres': double.parse(distance.text) * 1000,
                        'seconds': duration,
                      });
                      if (c.mounted) Navigator.pop(c);
                    } catch (_) {
                      if (c.mounted)
                        message(c, 'Vardi could not save your run. Try again.');
                    } finally {
                      if (mounted) setState(() => saving = false);
                    }
                  },
            child: Text(tr(c, 'Save run')),
          ),
        ],
      ),
    ),
  );
}

class RunHistory extends StatefulWidget {
  const RunHistory({super.key});
  @override
  State<RunHistory> createState() => _HistoryState();
}

class _HistoryState extends State<RunHistory> {
  int limit = 20;
  @override
  Widget build(BuildContext c) {
    final runs = VardiScope.of(c).records('run');
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(c, 'Run history')),
        actions: [
          IconButton(
            tooltip: tr(c, 'Log a run manually'),
            onPressed: () => openPage(c, const ManualRun()),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: PageBody(
        children: [
          if (runs.isEmpty)
            const PageTitle(
              'No runs yet',
              'Your recorded runs and routes will appear here.',
            ),
          for (final r in runs.take(limit))
            TileAction(
              Icons.route_rounded,
              '${((number(r.data['metres']) ?? 0) / 1000).toStringAsFixed(2)} km · ${elapsedText(number(r.data['seconds']) ?? 0)}',
              time(r.data['at']) == null
                  ? ''
                  : shortDate(c, time(r.data['at'])!),
              () => openPage(c, RunDetail(id: r.id)),
            ),
          if (runs.length > limit)
            TextButton(
              onPressed: () => setState(() => limit += 20),
              child: Text(tr(c, 'Load more')),
            ),
        ],
      ),
    );
  }
}

class RunDetail extends StatelessWidget {
  const RunDetail({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), r = app.data('run', id);
    final metres = number(r['metres']) ?? 0,
        seconds = number(r['seconds']) ?? 0;
    final comparable = app
        .records('run')
        .where(
          (a) =>
              a.id != id &&
              time(a.data['at'])?.isBefore(time(r['at']) ?? app.clock()) ==
                  true &&
              ((number(a.data['metres']) ?? 0) - metres).abs() <= 15,
        )
        .firstOrNull;
    final earlier = number(comparable?.data['seconds']);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(c, 'Run details')),
        actions: [
          IconButton(
            tooltip: tr(c, 'Delete run'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirmAction(
                c,
                'Delete run?',
                'This removes the saved result and route from this device.',
                'Delete',
              )) {
                await app.change(delete: [('run', id), ('route', id)]);
                if (c.mounted) Navigator.pop(c);
              }
            },
          ),
        ],
      ),
      body: PageBody(
        children: [
          if (r.isEmpty)
            const PageTitle(
              'Run unavailable',
              'This run may have been deleted.',
            )
          else ...[
            Panel(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Metric(
                      '${(metres / 1000).toStringAsFixed(2)} km',
                      'Distance',
                    ),
                  ),
                  Expanded(child: Metric(elapsedText(seconds), 'Elapsed')),
                  Expanded(
                    child: Metric(paceText(seconds, metres), 'Avg pace'),
                  ),
                ],
              ),
            ),
            space(12),
            FutureBuilder(
              future: app.storage.get('route', id),
              builder: (c, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting)
                  return const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  );
                return RouteMap(
                  points: objects(snapshot.data?.data['points']),
                  height: 225,
                  easy: r['mode'] != 'Benchmark',
                  paceTarget: (number(r['targetSeconds']) ?? 0) > 0
                      ? (number(r['target']) ?? 0) *
                            3.6 /
                            number(r['targetSeconds'])!
                      : null,
                );
              },
            ),
            space(12),
            const LineTitle('Run debrief'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      c,
                      r['source'] == 'manual'
                          ? 'Manual result'
                          : 'GPS recording',
                    ),
                    style: c.type.titleMedium,
                  ),
                  if (r['legacyRouteMissing'] == true)
                    Text(
                      tr(
                        c,
                        'Import a backup from 1.0.15 to recover this route.',
                      ),
                    ),
                  if (r['recovered'] == true)
                    Text(tr(c, 'This run includes a recovered session.')),
                  if (r['interval'] is Map)
                    Text(
                      tr(
                        c,
                        intervalLabel(
                          IntervalPreset.fromJson(
                            object(r['interval']),
                          ).at(seconds).phase,
                        ),
                      ),
                    ),
                  if (earlier != null)
                    Text(
                      tr(c, 'Previous comparable run: {time}', {
                        'time': elapsedText(earlier),
                      }),
                    ),
                  if (seconds > 0)
                    Text(
                      tr(c, 'Average speed: {speed} km/h', {
                        'speed': (metres / seconds * 3.6).toStringAsFixed(1),
                      }),
                    ),
                  if (number(r['moving']) case final moving?)
                    Text(
                      tr(c, 'Moving time: {time}', {
                        'time': elapsedText(moving),
                      }),
                    ),
                ],
              ),
            ),
            space(),
            SplitList(objects(r['splits'])),
          ],
        ],
      ),
    );
  }
}

class SplitList extends StatelessWidget {
  const SplitList(this.rows, {super.key});
  final List<Json> rows;
  @override
  Widget build(BuildContext c) => rows.isEmpty
      ? const SizedBox.shrink()
      : Panel(
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(tr(c, 'Splits ({count})', {'count': rows.length})),
            children: [
              for (final row in rows.take(100))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    '${((number(row['metres']) ?? 0) / 1000).toStringAsFixed(2)} km',
                  ),
                  trailing: Text(elapsedText(number(row['seconds']) ?? 0)),
                ),
            ],
          ),
        );
}

class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.points,
    this.height = 205,
    this.easy = true,
    this.paceTarget,
    this.title = 'Saved route',
    this.expandable = true,
  });
  final List<Json> points;
  final double height;
  final bool easy, expandable;
  final double? paceTarget;
  final String title;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final view = TransformationController();
  RouteGeometry? geometry;
  int count = -1;
  Json? first, last;

  @override
  void dispose() {
    view.dispose();
    super.dispose();
  }

  void zoom(double multiplier) {
    final matrix = view.value.clone(), scale = matrix.getMaxScaleOnAxis();
    final n = (scale * multiplier).clamp(1.0, 6.0) / scale;
    view.value = matrix..scaleByDouble(n, n, 1, 1);
  }

  @override
  Widget build(BuildContext c) {
    final points = widget.points;
    if (count != points.length ||
        !identical(first, points.firstOrNull) ||
        !identical(last, points.lastOrNull)) {
      count = points.length;
      first = points.firstOrNull;
      last = points.lastOrNull;
      geometry = RouteGeometry.fromRows(points);
    }
    final shape = geometry!,
        ready = shape.sections.any((section) => section.isNotEmpty);
    final scale = SpeedScale.forRun(
      benchmark: !widget.easy,
      target: widget.paceTarget,
    );
    return Panel(
      color: c.dark ? const Color(0xff1a261d) : const Color(0xffe5ece0),
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Text(tr(c, widget.title), style: c.type.labelLarge),
                ),
              ),
              if (ready && widget.expandable)
                IconButton(
                  tooltip: tr(c, 'Expand route'),
                  icon: const Icon(Icons.open_in_full_rounded, size: 19),
                  onPressed: () {
                    final snapshot = List<Json>.of(points);
                    openPage(
                      c,
                      Scaffold(
                        appBar: AppBar(title: Text(tr(c, 'Route viewer'))),
                        body: SafeArea(
                          child: LayoutBuilder(
                            builder: (c, limits) => PageBody(
                              children: [
                                RouteMap(
                                  points: snapshot,
                                  height: limits.maxHeight * .7,
                                  title: widget.title,
                                  easy: widget.easy,
                                  paceTarget: widget.paceTarget,
                                  expandable: false,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          SizedBox(
            height: widget.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  child: Semantics(
                    label: tr(c, 'GPS route preview'),
                    child: InteractiveViewer(
                      transformationController: view,
                      minScale: 1,
                      maxScale: 6,
                      boundaryMargin: const EdgeInsets.all(100),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _RoutePainter(shape, c.dark, scale),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!ready)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        tr(c, 'Route appears after reliable movement'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                if (ready)
                  PositionedDirectional(
                    end: 0,
                    bottom: 2,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          tooltip: tr(c, 'Zoom out'),
                          onPressed: () => zoom(.8),
                          icon: const Icon(Icons.remove_rounded),
                        ),
                        IconButton.filledTonal(
                          tooltip: tr(c, 'Zoom in'),
                          onPressed: () => zoom(1.25),
                          icon: const Icon(Icons.add_rounded),
                        ),
                        IconButton.filledTonal(
                          tooltip: tr(c, 'Fit route'),
                          onPressed: () => view.value = Matrix4.identity(),
                          icon: const Icon(Icons.fit_screen_outlined),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (ready) ...[
            space(4),
            Semantics(
              label: tr(c, 'Recorded speed legend'),
              child: Column(
                children: [
                  Container(
                    height: 4,
                    decoration: const BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                      gradient: LinearGradient(
                        colors: [routeSlow, routeCruise, routeFast],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final value in [scale.low, scale.mid, scale.high])
                        Expanded(
                          child: Text(
                            '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)} km/h',
                            textAlign: value == scale.low
                                ? TextAlign.start
                                : value == scale.high
                                ? TextAlign.end
                                : TextAlign.center,
                            style: c.type.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (shape.sections.any((s) => s.any((e) => e.weak)))
              Text(
                tr(c, 'Dashed segments indicate weak GPS'),
                style: c.type.labelSmall,
              ),
          ],
        ],
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.shape, this.dark, this.speed);
  final RouteGeometry shape;
  final bool dark;
  final SpeedScale speed;

  @override
  void paint(Canvas canvas, Size area) {
    final grid = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .09);
    for (double x = 0; x < area.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, area.height), grid);
    }
    for (double y = 0; y < area.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(area.width, y), grid);
    }
    final bounds = shape.bounds;
    if (bounds == null) return;
    final scale = math.min(
      math.max(1, area.width - 40) / math.max(1, bounds.width),
      math.max(1, area.height - 48) / math.max(1, bounds.height),
    );
    final centre = Offset(area.width / 2, (area.height - 12) / 2);
    Offset project(Offset p) => centre + (p - bounds.center) * scale;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 8
      ..color = (dark ? const Color(0xff0a140d) : Colors.white).withValues(
        alpha: .85,
      );
    final stroke = Paint()
      ..strokeWidth = 4.8
      ..strokeCap = StrokeCap.round;
    for (final section in shape.sections) {
      final path = Path();
      var move = true;
      for (final span in section) {
        final a = project(span.start.position), b = project(span.end.position);
        if (span.weak) {
          move = true;
          continue;
        }
        if (move) path.moveTo(a.dx, a.dy);
        final p = project(span.handleA), q = project(span.handleB);
        path.cubicTo(p.dx, p.dy, q.dx, q.dy, b.dx, b.dy);
        move = false;
      }
      canvas.drawPath(path, outline);
      for (final span in section) {
        final pixels =
            (span.end.position - span.start.position).distance * scale;
        final curved =
            span.handleA != span.start.position ||
            span.handleB != span.end.position;
        final aSpeed = span.start.speed, bSpeed = span.end.speed;
        final middle = aSpeed == null || bSpeed == null || aSpeed == bSpeed
            ? null
            : (speed.mid - aSpeed) / (bSpeed - aSpeed);
        final steps = span.weak
            ? (pixels / 4).ceil().clamp(3, 24)
            : (pixels / 8).ceil().clamp(curved ? 3 : 1, 16);
        Color color(double t) {
          final full = speed.between(span.start.speed, span.end.speed, t);
          return span.weak ? full.withValues(alpha: .55) : full;
        }

        var a = project(span.start.position), previous = 0.0;
        void draw(double t, bool visible) {
          final b = project(span.at(t));
          if (a != b && visible) {
            stroke.shader = ui.Gradient.linear(a, b, [
              color(previous),
              color(t),
            ]);
            canvas.drawLine(a, b, stroke);
          }
          a = b;
          previous = t;
        }

        for (var step = 1; step <= steps; step++) {
          final t = step / steps;
          final visible = !span.weak || step.isOdd;
          if (middle != null && middle > previous && middle < t)
            draw(middle, visible);
          draw(t, visible);
        }
      }
    }
    if (shape.start case final first?) {
      final start = project(first);
      canvas.drawCircle(start, 6, Paint()..color = Colors.white);
      canvas.drawCircle(start, 4, Paint()..color = routeCruise);
    }
    if (shape.end case final last?) {
      final end = project(last);
      canvas.drawCircle(end, 7, Paint()..color = Colors.white);
      canvas.drawCircle(end, 5, Paint()..color = orange);
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      !identical(old.shape, shape) ||
      old.dark != dark ||
      old.speed.low != speed.low ||
      old.speed.mid != speed.mid ||
      old.speed.high != speed.high;
}

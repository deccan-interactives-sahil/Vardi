import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/model.dart';
import '../../app/scope.dart';
import '../../core/ui.dart';
import '../profile/profile_page.dart';
import '../preparation/prep_pages.dart' show PhysicalPage;
import '../running/run_pages.dart';
import '../running/track.dart';
import 'exercise_demo.dart';
import 'training.dart';

Future<void> openWorkout(BuildContext c, Session? session) async {
  final app = VardiScope.read(c);
  final draft = app.data('draft', 'workout');
  if (draft.isNotEmpty) {
    await openPage(c, const WorkoutPage());
    return;
  }
  if (session == null) return;
  if (!session.rest && !app.freeSession(session) && !app.paid) {
    await openPage(c, const PassesPage());
    return;
  }
  await openPage(c, WorkoutPage(session: session));
}

class TrainPage extends StatefulWidget {
  const TrainPage({super.key});
  @override
  State<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends State<TrainPage> {
  int? selected;
  bool moving = false;
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c);
    final week =
        selected ?? app.todaySession?.week ?? app.nextSession?.week ?? 1;
    final end = app.plan.lastOrNull?.week ?? 1;
    final rows = app.plan.where((s) => s.week == week).toList();
    return PageBody(
      children: [
        const PageTitle(
          'Train',
          'Follow a plan, record a run, or rehearse your physical test.',
        ),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => openPage(c, const RunPage()),
                icon: const Icon(Icons.route_outlined),
                label: Text(tr(c, 'GPS run')),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: OutlinedButton(
                onPressed: () => openPage(c, const IntervalPage()),
                child: Text(tr(c, 'Intervals')),
              ),
            ),
          ],
        ),
        space(),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(c, 'Week {week} · {phase}', {
                        'week': week,
                        'phase': tr(c, rows.firstOrNull?.phase ?? 'Base'),
                      }),
                      style: c.type.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: tr(c, 'Previous week'),
                    icon: const Icon(Icons.chevron_left),
                    onPressed: week <= 1
                        ? null
                        : () => setState(() => selected = week - 1),
                  ),
                  IconButton(
                    tooltip: tr(c, 'Next week'),
                    icon: const Icon(Icons.chevron_right),
                    onPressed: week >= end
                        ? null
                        : () => setState(() => selected = week + 1),
                  ),
                ],
              ),
              for (final s in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: 8,
                  leading: Icon(
                    app.done(s)
                        ? Icons.check_circle_outline
                        : s.rest
                        ? Icons.spa_outlined
                        : Icons.play_circle_outline,
                    color: app.done(s)
                        ? c.colors.secondary
                        : c.colors.onSurfaceVariant,
                  ),
                  title: Text(tr(c, s.kind)),
                  subtitle: Text(shortDate(c, s.date)),
                  trailing: Text(tr(c, '{count} min', {'count': s.minutes})),
                  onTap: () => openWorkout(c, s),
                ),
            ],
          ),
        ),
        space(),
        if (app.missedMove case (final missed, final slot))
          TileAction(
            Icons.calendar_today_outlined,
            'Reschedule missed workout',
            tr(c, '{workout} can move to {date}', {
              'workout': tr(c, missed.kind),
              'date': shortDate(c, slot.date),
            }),
            moving
                ? null
                : () async {
                    setState(() => moving = true);
                    try {
                      if (await confirmAction(
                            c,
                            'Move missed workout?',
                            'This swaps training and recovery dates without adding a session.',
                            'Move workout',
                          ) &&
                          c.mounted) {
                        final saved = await app.rescheduleMissed(missed.id);
                        if (c.mounted)
                          message(
                            c,
                            saved
                                ? 'Workout rescheduled'
                                : 'No suitable recovery slot remains',
                          );
                      }
                    } catch (_) {
                      if (c.mounted) message(c, 'Workout could not be saved.');
                    } finally {
                      if (mounted) setState(() => moving = false);
                    }
                  },
          ),
        if (app.records('checkin').firstOrNull case final check?
            when check.data['applied'] != true &&
                (check.data['multiplier'] as num? ?? 1) < 1)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(c, 'Suggested recovery adjustment'),
                  style: c.type.titleMedium,
                ),
                Text(
                  tr(c, check.data['reason'] as String? ?? 'Planned workload'),
                ),
                TextButton(
                  onPressed: () async {
                    await app.acceptWorkload();
                    if (c.mounted) message(c, 'Future sessions adjusted');
                  },
                  child: Text(tr(c, 'Apply to upcoming sessions')),
                ),
              ],
            ),
          ),
        space(10),
        TileAction(
          Icons.rule_folder_outlined,
          'Physical Test Lab',
          'Record event results and practice marks',
          () => openPage(c, const PhysicalPage()),
        ),
        TileAction(
          Icons.auto_stories_outlined,
          'Exercise guide',
          'Form cues for common drills',
          () => openPage(c, const MovementGuide()),
        ),
        TileAction(
          Icons.restaurant_outlined,
          'Nutrition and recovery',
          'Meals, servings and budgets',
          () => openPage(c, const FoodPage()),
        ),
      ],
    );
  }
}

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, this.session});
  final Session? session;
  @override
  State<WorkoutPage> createState() => _WorkoutState();
}

class _WorkoutState extends State<WorkoutPage> with WidgetsBindingObserver {
  late final AppModel app;
  WorkoutClock? clock;
  Timer? ticker;
  bool loading = true, finishing = false;
  int effort = 5, fatigue = 4, lastSaved = 0;
  bool pain = false;
  Future<void> pendingSave = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    app = VardiScope.read(context);
    final record = app.data('draft', 'workout');
    try {
      if (record.isNotEmpty) {
        clock = WorkoutClock.restore(record);
      }
    } catch (_) {
      /* A new session can replace an invalid checkpoint. */
    }
    if (clock == null && widget.session != null) {
      clock = WorkoutClock(widget.session!, app.clock())..play(app.clock());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (clock != null) await save();
      if (!mounted) return;
      setState(() => loading = false);
      ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        final workout = clock;
        if (workout == null || workout.finished || workout.started == null)
          return;
        final changed = workout.tick(app.clock());
        if (changed || app.clock().millisecondsSinceEpoch - lastSaved > 5000) {
          unawaited(save());
        }
        if (changed) cue();
        setState(() {});
      });
    });
  }

  Future<void> save() async {
    final value = clock;
    if (value == null || finishing) return;
    lastSaved = app.clock().millisecondsSinceEpoch;
    final snapshot = value.toJson(app.clock());
    final write = pendingSave.then(
      (_) => app.store('draft', 'workout', snapshot),
    );
    pendingSave = write.then((_) {}, onError: (Object _) {});
    try {
      await write;
    } catch (_) {
      if (mounted) message(context, 'Workout could not be saved.');
    }
  }

  void cue() {
    unawaited(HapticFeedback.selectionClick());
    final d = clock;
    if (d != null && app.voice && mounted)
      unawaited(
        app.device.speak(
          tr(
            context,
            d.finished
                ? 'Workout complete'
                : d.rest
                ? 'Recover'
                : d.exercise.code,
          ),
          app.locale,
        ),
      );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && clock?.started != null) {
      unawaited(save());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    super.dispose();
  }

  void change(void Function(WorkoutClock, DateTime) work) {
    final data = clock;
    if (data == null) return;
    setState(() => work(data, app.clock()));
    unawaited(save());
  }

  Future<void> finish() async {
    if (finishing || clock == null) return;
    setState(() => finishing = true);
    try {
      await pendingSave;
      await app.finishWorkout(
        clock!,
        effort: effort,
        fatigue: fatigue,
        pain: pain,
      );
      if (mounted) {
        Navigator.pop(context);
        message(context, 'Workout saved');
      }
    } catch (_) {
      if (mounted) message(context, 'Workout could not be saved.');
    } finally {
      if (mounted) setState(() => finishing = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final w = clock;
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (ok, _) {
        if (ok && !finishing && clock != null) {
          clock!.pause(app.clock());
          unawaited(save());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr(c, 'Guided workout')),
          actions: [
            if (w != null)
              IconButton(
                tooltip: tr(c, 'Discard workout'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () async {
                  if (await confirmAction(
                        c,
                        'Discard workout?',
                        'Your unsaved workout progress will be removed.',
                        'Discard',
                      ) &&
                      c.mounted) {
                    ticker?.cancel();
                    await app.remove('draft', 'workout');
                    clock = null;
                    if (c.mounted) Navigator.pop(c);
                  }
                },
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : w == null
              ? Center(child: Text(tr(c, 'No saved workout')))
              : w.finished
              ? PageBody(
                  children: [
                    const PageTitle(
                      'Workout complete',
                      'Record how it felt to help shape your upcoming sessions.',
                    ),
                    Panel(child: Metric('${w.completed}', 'Sets completed')),
                    space(),
                    slider(
                      c,
                      'Effort',
                      effort,
                      (n) => setState(() => effort = n),
                    ),
                    slider(
                      c,
                      'Fatigue',
                      fatigue,
                      (n) => setState(() => fatigue = n),
                    ),
                    CheckboxListTile(
                      value: pain,
                      onChanged: (v) => setState(() => pain = v ?? false),
                      title: Text(tr(c, 'I felt pain or unusual discomfort')),
                    ),
                    FilledButton(
                      onPressed: finishing ? null : finish,
                      child: Text(tr(c, 'Save workout')),
                    ),
                  ],
                )
              : active(c, w),
        ),
      ),
    );
  }

  Widget slider(
    BuildContext c,
    String label,
    int value,
    ValueChanged<int> changed,
  ) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${tr(c, label)} · $value/10', style: c.type.titleMedium),
        Slider(
          min: 1,
          max: 10,
          divisions: 9,
          value: value.toDouble(),
          label: '$value',
          onChanged: (v) => changed(v.round()),
        ),
      ],
    ),
  );

  Widget active(BuildContext c, WorkoutClock w) {
    final e = w.exercise, rest = w.rest, now = app.clock();
    final running = w.started != null, accent = c.colors.primary;
    final remaining = w.limit > 0 ? w.remaining(now) : w.seconds(now);
    final cueText = rest
        ? 'Walk or rest before the next set'
        : exerciseNotes[e.code] ??
              'Keep your movement controlled. Stop if you feel pain.';
    final demo = rest ? null : ExerciseDemoKind.forExercise(e.code);
    final next = w.set < e.sets
        ? (rest || e.rest == 0 ? e.code : 'Recovery')
        : w.session.drills.skip(w.index + 1).firstOrNull?.code;
    final estimated =
        math.max(0, w.limit - w.seconds(now)) +
        w.session.drills
            .skip(w.index + 1)
            .fold<int>(0, (n, d) => n + d.estimate) +
        (e.sets - w.set) * (e.seconds + e.rest);
    return PageBody(
      maxWidth: 560,
      children: [
        Text(
          tr(c, w.session.kind),
          style: c.type.labelMedium?.copyWith(color: c.colors.onSurfaceVariant),
        ),
        space(5),
        Text(tr(c, rest ? 'Recover' : e.code), style: c.type.headlineLarge),
        space(7),
        Text(
          tr(c, 'Exercise {current} of {total}', {
            'current': w.index + 1,
            'total': w.session.drills.length,
          }),
        ),
        space(17),
        Panel(
          color: c.colors.surfaceContainerLow,
          child: Column(
            children: [
              TimerDial(
                label: running
                    ? tr(c, rest ? 'Recovery' : 'Work')
                    : tr(c, 'Paused'),
                text: elapsedText(remaining),
                fraction: w.limit > 0 ? remaining / w.limit : null,
                accent: accent,
              ),
              Text(
                tr(c, 'Set {set} of {total}', {'set': w.set, 'total': e.sets}),
                style: c.type.titleMedium?.copyWith(color: accent),
              ),
              if (e.reps > 0 && !rest)
                Text(
                  tr(c, '{count} reps', {'count': e.reps}),
                  style: c.type.titleLarge,
                ),
              if (e.metres > 0 && !rest) Text('${e.metres} m'),
            ],
          ),
        ),
        space(12),
        if (next != null) ...[
          Panel(
            color: c.colors.surfaceContainerHighest,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(c, 'Up next'), style: c.type.labelMedium),
                space(4),
                Text(tr(c, next), style: c.type.titleMedium),
                Text(
                  tr(c, 'About {count} min left', {
                    'count': (estimated / 60).ceil(),
                  }),
                ),
              ],
            ),
          ),
          space(8),
        ],
        Text(tr(c, cueText), style: c.type.bodyMedium),
        space(10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: Icon(
                  running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                onPressed: () => change((w, now) {
                  if (running) {
                    w.pause(now);
                  } else {
                    w.play(now);
                  }
                }),
                label: Text(tr(c, running ? 'Pause' : 'Resume')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  change((w, t) => w.next(t));
                  cue();
                },
                child: Text(tr(c, rest ? 'End rest' : 'Complete set')),
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: () async {
            if (await confirmAction(
                  c,
                  'Skip this exercise?',
                  'This exercise will be marked skipped.',
                  'Skip',
                ) &&
                mounted) {
              change((w, t) => w.next(t, skip: true));
              cue();
            }
          },
          child: Text(tr(c, 'Skip exercise')),
        ),
        if (demo != null)
          TextButton.icon(
            onPressed: () {
              change((clock, now) => clock.pause(now));
              showModalBottomSheet<void>(
                context: c,
                useSafeArea: true,
                isScrollControlled: true,
                builder: (sheet) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LineTitle(demo.title),
                        ExerciseDemo(kind: demo),
                        space(8),
                        Text(tr(sheet, cueText)),
                      ],
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.accessibility_new_rounded),
            label: Text(tr(c, 'View form · pauses timer')),
          ),
      ],
    );
  }
}

class TimerDial extends StatelessWidget {
  const TimerDial({
    super.key,
    required this.text,
    required this.label,
    required this.accent,
    this.fraction,
  });
  final String text, label;
  final Color accent;
  final double? fraction;
  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (c, bounds) {
      final size = math.min(218.0, bounds.maxWidth);
      return SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DialPainter(
                  accent,
                  c.colors.outlineVariant,
                  fraction,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(25),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      text,
                      style: numerals(c.type.displaySmall, size: 53),
                    ),
                  ),
                  Text(
                    label,
                    style: c.type.labelMedium?.copyWith(color: accent),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.accent, this.rim, this.value);
  final Color accent, rim;
  final double? value;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), r = size.width / 2 - 9;
    final tick = Paint()
      ..color = rim
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final a = math.pi * i / 30;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        center + d * (r - (i % 5 == 0 ? 19 : 14)),
        center + d * (r - 10),
        tick,
      );
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = rim;
    canvas.drawCircle(center, r, ring);
    if (value == null || value! <= 0) return;
    ring.color = accent;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2,
      math.pi * 2 * value!.clamp(0, 1),
      false,
      ring,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.accent != accent || old.rim != rim || old.value != value;
}

const exerciseNotes = <String, String>{
  'Controlled acceleration':
      'Use a clear, level lane. Build speed smoothly and walk back between efforts.',
  'Supervised shot-put technique':
      'Use the implement specified by your unit and practise only in a designated throwing area with a coach.',
  'Warm up':
      'Walk briskly, then build to a comfortable jog and gentle range of motion.',
  'Cool down':
      'Slow to a walk and allow your breathing to return to a comfortable rhythm.',
  'Easy run': 'Keep a conversational pace and relaxed shoulders.',
  'Run and walk': 'Alternate a comfortable jog with walking as needed.',
  'Steady intervals':
      'Run at a steady, controlled effort. Walk in the recovery periods.',
  'Incline push-up':
      'Use a stable surface and keep shoulders and hips aligned.',
  'Supported pull-up':
      'Use a secure bar and lower under control without swinging.',
  'Bodyweight squat':
      'Keep your heels supported and bend comfortably through the knees and hips.',
  'Plank':
      'Brace gently and continue breathing while keeping your back neutral.',
  'Easy mobility': 'Work through a comfortable range. Avoid forcing a stretch.',
  'Relaxed strides':
      'Build speed gradually on a clear surface. Use full walking recovery.',
  'Supervised event practice':
      'Use a designated throwing area with a qualified coach.',
  'Timed benchmark':
      'Use a measured course and record the result in the physical test simulator.',
};

class MovementGuide extends StatelessWidget {
  const MovementGuide({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(tr(c, 'Exercise guide'))),
    body: PageBody(
      children: [
        for (final e in exerciseNotes.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(tr(c, e.key)),
                children: [
                  if (ExerciseDemoKind.forExercise(e.key) case final demo?)
                    ExerciseDemo(kind: demo),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(tr(c, e.value), style: c.type.bodyMedium),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class IntervalPage extends StatelessWidget {
  const IntervalPage({super.key});
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.read(c);
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Intervals'))),
      body: PageBody(
        children: [
          const PageTitle(
            'Interval timer',
            'Choose a work and recovery preset.',
          ),
          for (final preset in IntervalPreset.options)
            TileAction(
              Icons.timelapse_rounded,
              tr(c, '{sets} rounds · {work}s work', {
                'sets': preset.rounds,
                'work': preset.work,
              }),
              tr(c, '{rest}s recovery', {'rest': preset.recovery}),
              () async {
                if (app.data('draft', 'workout').isNotEmpty) {
                  await openPage(c, const WorkoutPage());
                  return;
                }
                final now = app.clock();
                final s = Session(
                  'interval:${now.microsecondsSinceEpoch}',
                  app.today,
                  0,
                  'Base',
                  'Interval run',
                  [
                    const Exercise('Warm up', seconds: 300),
                    Exercise(
                      'Steady intervals',
                      seconds: preset.work,
                      sets: preset.rounds,
                      rest: preset.recovery,
                    ),
                    const Exercise('Cool down', seconds: 240),
                  ],
                  'Moderate',
                );
                if (c.mounted) await openPage(c, WorkoutPage(session: s));
              },
            ),
        ],
      ),
    );
  }
}

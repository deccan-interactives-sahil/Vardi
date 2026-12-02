import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vardi/core/catalog.dart';
import 'package:vardi/features/running/track.dart';
import 'package:vardi/features/training/exercise_demo.dart';
import 'package:vardi/features/training/training.dart';

void main() {
  final at = DateTime.utc(2026, 11, 30, 8);

  test(
    'interval presets roll over exactly and finish without an extra rest',
    () {
      final p = IntervalPreset.options.first;
      expect(p.at(-1), (phase: IntervalPhase.work, round: 1, remaining: 60));
      expect(p.at(60), (
        phase: IntervalPhase.recovery,
        round: 1,
        remaining: 90,
      ));
      expect(p.at(149.99), (
        phase: IntervalPhase.recovery,
        round: 1,
        remaining: 1,
      ));
      expect(p.at(150), (phase: IntervalPhase.work, round: 2, remaining: 60));
      expect(p.at(p.duration), (
        phase: IntervalPhase.complete,
        round: 4,
        remaining: 0,
      ));
      expect(p.at(3000), (
        phase: IntervalPhase.complete,
        round: 4,
        remaining: 0,
      ));
    },
  );

  test(
    'interval time freezes paused and restores custom preset after an interruption',
    () {
      final p = IntervalPreset.options[1];
      final session = RunSession(
        '15',
        at,
        'Interval',
        1600,
        0,
        RunTrack(splitLength: 400),
        interval: p,
      );
      session.resume(at);
      session.pause(at.add(const Duration(seconds: 44)));
      final next = RunSession.restore(
        object(jsonDecode(jsonEncode(session.checkpoint()))),
      );
      expect(next.interval, p);
      expect(next.interval!.at(next.elapsed(at.add(const Duration(days: 2)))), (
        phase: IntervalPhase.recovery,
        round: 1,
        remaining: 46,
      ));
      final resumed = at.add(const Duration(minutes: 20));
      next.resume(resumed);
      expect(
        next.interval!.at(
          next.elapsed(resumed.add(const Duration(seconds: 46))),
        ),
        (phase: IntervalPhase.work, round: 2, remaining: 30),
      );
      final legacy = session.checkpoint()..remove('interval');
      expect(RunSession.restore(legacy).interval, IntervalPreset.options.first);
    },
  );

  test(
    'journal playback keeps the edge across the checkpoint and never credits paused movement',
    () {
      final original = RunSession(
        '19',
        at,
        'Benchmark',
        1600,
        400,
        RunTrack(splitLength: 100),
      );
      original.resume(at);
      Json fix(int second, double metres) => {
        'la': 0,
        'lo': metres / 111195,
        'a': 4.0,
        'speed': 5.0,
        't': at.add(Duration(seconds: second)).millisecondsSinceEpoch,
      };
      void add(RunSession r, int second, double metres) =>
          r.ingest(fix(second, metres), at.add(Duration(seconds: 80)));
      for (var i = 0; i <= 18; i++) {
        add(original, i, i * 5.0);
      }
      final restored = RunSession.restore(
        object(jsonDecode(jsonEncode(original.checkpoint()))),
      );
      add(restored, 18, 90); // duplicate last journal fix
      for (var i = 19; i <= 25; i++) {
        add(restored, i, i * 5.0);
        add(original, i, i * 5.0);
      }
      expect(restored.track.metres, closeTo(original.track.metres, .00001));
      expect(restored.track.splits.single['elapsed'], closeTo(20, .02));
      expect(restored.track.points.where((p) => p['gap'] == true), isEmpty);
      restored.pause(at.add(const Duration(seconds: 25)));
      final oldDistance = restored.track.metres;
      restored.resume(at.add(const Duration(seconds: 60)));
      add(restored, 60, 200);
      expect(restored.track.metres, oldDistance);
      expect(restored.track.points.last['gap'], isTrue);
    },
  );

  test(
    'skipping a paused recovery skips the whole exercise and preserves actual session time',
    () {
      final session = Session('p:w1-0', at, 1, 'Base', 'Intervals', const [
        Exercise('Steady intervals', seconds: 10, sets: 3, rest: 5),
        Exercise('Cool down', seconds: 4),
      ], 'Easy');
      final clock = WorkoutClock(session, at)..play(at);
      expect(clock.tick(at.add(const Duration(seconds: 10))), isTrue);
      clock.pause(at.add(const Duration(seconds: 13)));
      final restored = WorkoutClock.restore(
        clock.toJson(at.add(const Duration(seconds: 80))),
      );
      restored.next(at.add(const Duration(minutes: 7)), skip: true);
      expect(restored.exercise.code, 'Cool down');
      expect(restored.started, isNull);
      expect(restored.rest, isFalse);
      expect(restored.completed, 1);
      expect(restored.totalSeconds(at.add(const Duration(hours: 1))), 13);
      restored.play(at.add(const Duration(minutes: 10)));
      expect(
        restored.tick(at.add(const Duration(minutes: 10, seconds: 50))),
        isTrue,
      );
      expect(restored.totalSeconds(at.add(const Duration(hours: 3))), 17);
    },
  );

  testWidgets(
    'exercise illustrations expose controlled frames with reduced motion',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const Scaffold(
              body: ExerciseDemo(kind: ExerciseDemoKind.squat),
            ),
          ),
        ),
      );
      final semantics = tester.ensureSemantics();
      try {
        expect(
          find.bySemanticsLabel('Bodyweight squat · Start position'),
          findsOneWidget,
        );
        await tester.tap(find.text('Lower'));
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Bodyweight squat · Lower'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Start position'));
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Bodyweight squat · Start position'),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
    },
  );
}

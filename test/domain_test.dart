import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:vardi/app/model.dart';
import 'package:vardi/core/catalog.dart';
import 'package:vardi/core/repository.dart';
import 'package:vardi/features/preparation/exams.dart';
import 'package:vardi/features/profile/food.dart';
import 'package:vardi/features/profile/migration.dart';
import 'package:vardi/features/running/track.dart';
import 'package:vardi/features/training/training.dart';

final now = DateTime.utc(2026, 11, 30, 8);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async {
    catalog = await Catalog.load();
  });

  test('all existing routes resolve event and source data', () {
    expect(catalog.tracks, hasLength(12));
    for (final track in catalog.tracks) {
      for (final post in objects(track['posts'])) {
        for (final sex in ['M', 'F']) {
          final candidate = Candidate(
            track: track['id'] as String,
            post: post['id'] as String,
            sex: sex,
          );
          final rule = catalog.rules(candidate);
          expect(rule.source['url'], startsWith('https://'));
          expect(rule.run.metres, greaterThan(0));
          expect(
            rule.events.map((e) => e.id).toSet(),
            hasLength(rule.events.length),
          );
          expect(
            catalog.preliminary(candidate).values.every((v) => v == null),
            isTrue,
          );
        }
      }
    }
  });

  test('source-based Army and Maharashtra scoring and Delhi age variants', () {
    final army = catalog.rules(const Candidate());
    expect(army.run.score(350), 36);
    expect(army.run.score(390), 0);
    expect(army.events.firstWhere((e) => e.id == 'pullup').score(9), 33);
    final mh = catalog.rules(
      const Candidate(track: 'mahapolice', post: '', sex: 'F'),
    );
    expect(mh.events.map((e) => e.id), ['run', 'sprint', 'shot']);
    expect(mh.run.metres, 800);
    expect(mh.run.score(200), isNull);
    expect(mh.run.passed(200), isNull);
    expect(mh.events[2].manualMax, 15);
    final delhi = catalog.rules(
      const Candidate(track: 'delhi', post: '', sex: 'F', age: 35),
    );
    expect(delhi.run.metres, 1600);
    expect(delhi.run.cutoff, 540);
    final afcat = catalog.rules(
      const Candidate(track: 'afcat', post: 'flying'),
    );
    expect(afcat.run.passed(550), isNull);
  });

  test(
    'plan considers available time, date, equipment, and adaptive safeguards',
    () {
      final p = Candidate(
        start: now,
        days: 4,
        weeks: 12,
        minutes: 30,
        equipment: true,
        testDate: now.add(const Duration(days: 75)),
      );
      final rules = catalog.rules(p);
      final planner = const TrainingPlanner();
      final plan = planner.generate(p, rules, now);
      expect(plan.length, 75);
      expect(plan.last.phase, 'Taper');
      expect(plan.where((s) => s.week == 1 && !s.rest), hasLength(4));
      expect(
        plan.any((s) => s.drills.any((d) => d.code == 'Supported pull-up')),
        isTrue,
      );
      expect(
        plan.where((s) => !s.rest).every((s) => s.minutes <= p.minutes + 2),
        isTrue,
      );
      expect(adapt(scheduled: 4, completed: 1).multiplier, .8);
      expect(
        adapt(
          scheduled: 4,
          completed: 4,
          recent: 700,
          baseline: 550,
        ).multiplier,
        .85,
      );
      expect(adapt(scheduled: 4, completed: 4, effort: 9).multiplier, .65);
      expect(adapt(scheduled: 4, completed: 4, pain: true).multiplier, 0);
      expect(
        adapt(
          scheduled: 4,
          completed: 4,
          recent: 390,
          baseline: 550,
        ).multiplier,
        1,
      );
    },
  );

  test(
    'guided timers change phases, preserve elapsed state and restore paused',
    () {
      final s = Session('r:w1-0', now, 1, 'Base', 'Intervals', const [
        Exercise('Steady intervals', seconds: 10, sets: 2, rest: 5),
        Exercise('Cool down', seconds: 4),
      ], 'Easy');
      final workout = WorkoutClock(s, now)..play(now);
      expect(workout.tick(now.add(const Duration(seconds: 9))), isFalse);
      expect(workout.tick(now.add(const Duration(seconds: 10))), isTrue);
      expect(workout.rest, isTrue);
      final restored = WorkoutClock.restore(
        workout.toJson(now.add(const Duration(seconds: 13))),
      );
      expect(restored.started, isNull);
      expect(restored.remaining(now.add(const Duration(days: 1))), 2);
      restored.play(now.add(const Duration(seconds: 13)));
      expect(restored.tick(now.add(const Duration(seconds: 15))), isTrue);
      expect(restored.set, 2);
      expect(restored.rest, isFalse);
    },
  );

  test('GPS geodesic, duplicate filters, distance and interpolated splits', () {
    final t = now.millisecondsSinceEpoch, track = RunTrack(splitLength: 100);
    const deg = 1 / 111195.0;
    bool fix(
      int seconds,
      double metres, {
      double accuracy = 4,
      double speed = 5,
    }) => track.ingest(
      Fix(0, metres * deg, t + seconds * 1000, accuracy, speed),
      from: t,
      now: t + seconds * 1000,
      offset: 0,
    );
    expect(distanceMetres(0, 179.999, 0, -179.999), closeTo(222.4, 1));
    expect(fix(0, 0), isTrue);
    for (var second = 1; second <= 24; second++) {
      fix(second, second * 5.2);
    }
    fix(24, 5000);
    expect(track.metres, closeTo(124.8, .5));
    expect(track.splits, hasLength(1));
    expect(track.splits.first['elapsed'], closeTo(100 / 5.2, .1));
    expect(fix(25, 140, accuracy: 50), isFalse);
    expect(track.accuracy, 50);
    expect(track.quality, 'Weak signal');
    expect(fix(26, 1200), isFalse);
    expect(track.metres, closeTo(124.8, .5));
    track.segment();
    fix(40, 200);
    expect(track.points.last['gap'], isTrue);
  });

  test('stationary jitter and zero-fix run recovery add no distance', () {
    final session = RunSession(
      '20',
      now,
      'Easy',
      1600,
      0,
      RunTrack(splitLength: 400),
    )..resume(now);
    for (var n = 0; n < 12; n++) {
      session.ingest({
        'la': 20 + n % 2 * .000012,
        'lo': 73,
        't': now.millisecondsSinceEpoch + n * 1000,
        'a': 4,
        'speed': 0,
      }, now.add(Duration(seconds: n)));
    }
    expect(session.track.metres, 0);
    final early = RunSession(
      '21',
      now,
      'Easy',
      1600,
      0,
      RunTrack(splitLength: 400),
    );
    final resumed = RunSession.restore(early.checkpoint());
    expect(resumed.recovered, isTrue);
    expect(resumed.active, isFalse);
    expect(resumed.elapsed(now.add(const Duration(minutes: 4))), 0);
  });

  test(
    'scoring includes negatives, abandoned questions, timings and saved flags',
    () {
      final questions = dailyQuestions(catalog, 'afcat', now);
      expect(questions.every((q) => Question.valid(q.data)), isTrue);
      final e = ExamClock(
        'attempt',
        'Daily practice',
        questions,
        now,
        1,
        track: 'afcat',
        lastViewed: now,
      );
      e.answers[questions.first.id] = questions.first.answer;
      e.answers[questions[1].id] = (questions[1].answer + 1) % 4;
      e.flags.add(questions[1].id);
      e.jump(1, now.add(const Duration(seconds: 7)));
      final restored = ExamClock.restore(e.toJson());
      expect(restored.flags, contains(questions[1].id));
      expect(restored.remaining(now.add(const Duration(seconds: 61))), 0);
      final result = restored.score(3, 1, now.add(const Duration(seconds: 60)));
      expect(result['marks'], 2);
      expect(result['unanswered'], questions.length - 2);
      expect(object(result['timings'])[questions.first.id], 7);
    },
  );

  test(
    'nutrition estimates require adult measurements and budgets affect ingredients',
    () {
      expect(
        calorieEstimate(const Candidate(age: 17, weight: 60, height: 172)),
        isNull,
      );
      expect(
        calorieEstimate(const Candidate(age: 24, weight: 60, height: 172)),
        greaterThan(1200),
      );
      final basic = mealPlan('Maharashtra', 100, 'veg', 1);
      final larger = mealPlan('Maharashtra', 200, 'veg', 1);
      expect(larger.length, greaterThan(basic.length));
      expect(
        larger.fold<double>(0, (n, r) => n + r.cost),
        lessThanOrEqualTo(200),
      );
    },
  );

  test(
    'backup import deduplicates rows, keeps routes optional and ignores legacy entitlement flags',
    () async {
      final app = AppModel(catalog, MemoryRepository(), clock: () => now);
      await app.load();
      final raw = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'vardi-training',
            'version': 2,
            'entitlements': {'allAccess': true},
            'profile': {
              'examId': 'mahapolice',
              'P': {'g': 'F', 'days': 4, 'weeks': 12},
              'startDate': '2026-11-01',
              'done': {'w1-0': true},
            },
            'runs': [
              {
                'km': 1.6,
                's': 520,
                'at': '2026-11-01T00:00:00Z',
                'route': [
                  {'la': 22, 'lo': 72},
                  {'la': 22.01, 'lo': 72.01},
                ],
              },
            ],
            'logs': [
              {
                'entry': 'mahapolice///F',
                'istDate': '2026-11-01',
                'v': {'run': 215, 'sprint': 17, 'shot': 4.6},
              },
            ],
          }),
        ),
      );
      await app.import(raw, changeProfile: true);
      await app.import(raw, changeProfile: false);
      expect(app.candidate?.track, 'mahapolice');
      expect(app.records('run'), hasLength(1));
      expect(app.records('completion'), hasLength(1));
      expect(app.records('assessment'), hasLength(1));
      expect(app.paid, isFalse);
      expect(
        utf8.decode(await app.export(coordinates: false)),
        isNot(contains('"lo"')),
      );
      expect(
        utf8.decode(await app.export(coordinates: true)),
        contains('"lo"'),
      );
      expect(
        () => decodeBackup(Uint8List.fromList([1, 2, 3]), catalog),
        throwsFormatException,
      );
    },
  );
}

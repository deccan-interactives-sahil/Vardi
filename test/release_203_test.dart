import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vardi/app/model.dart';
import 'package:vardi/core/catalog.dart';
import 'package:vardi/core/repository.dart';
import 'package:vardi/features/preparation/assessment.dart';
import 'package:vardi/features/preparation/exams.dart';
import 'package:vardi/features/preparation/free_sample.dart';
import 'package:vardi/features/running/route_geometry.dart';
import 'package:vardi/features/running/track.dart';

final now = DateTime.utc(2026, 12, 1, 8);

Json fix(
  double x,
  double y, {
  double? speed,
  bool weak = false,
  bool gap = false,
}) => {
  'la': 19 + y / 100000,
  'lo': 72 + x / 100000,
  'spd': speed,
  'weak': weak,
  'gap': gap,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async => catalog = await Catalog.load());

  test('short routes keep endpoints and remove stationary duplicates', () {
    expect(RouteGeometry.fromRows([]).bounds, isNull);
    final single = RouteGeometry.fromRows([fix(0, 0), fix(0, 0)]);
    expect(single.start, Offset.zero);
    expect(single.end, Offset.zero);
    expect(single.sections.single, isEmpty);
    final two = RouteGeometry.fromRows([fix(0, 0), fix(4, 0)]);
    final span = two.sections.single.single;
    expect(span.at(0), two.start);
    expect(span.at(1), two.end);
    expect(span.at(.5).dy, 0);
    expect(span.at(.5).dx, closeTo(two.end!.dx / 2, 1e-8));
  });

  test('cubic spans curve without cutting corners or bridging GPS gaps', () {
    final curved = RouteGeometry.fromRows([
      fix(0, 0),
      fix(4, 0, speed: 7),
      fix(9, 2, speed: 16),
      fix(9, 7, speed: 13),
      fix(9, 9, weak: true),
      fix(14, 9, gap: true),
      fix(15, 9),
    ]);
    expect(curved.sections.map((s) => s.length), [4, 1]);
    final first = curved.sections.first.first;
    expect(first.at(.5).dy.abs(), greaterThan(.01));
    expect(first.at(.5).dy.abs(), lessThan(2.2));
    final second = curved.sections.first[1];
    expect(first.at(1), second.at(0));
    expect(second.handleB, second.end.position);
    expect(curved.sections.first.last.weak, isTrue);
    expect(
      curved.sections.first.last.end.position,
      isNot(curved.sections.last.first.start.position),
    );
    expect(first.start.speed, isNull);
    final disconnected = RouteGeometry.fromRows([fix(0, 0), {}, fix(5, 4)]);
    expect(disconnected.sections.expand((s) => s), isEmpty);
    expect(disconnected.end, isNot(disconnected.start));
  });

  test('visual speed scale gives continuous labelled effort colours', () {
    final free = SpeedScale.forRun(benchmark: false, target: 30);
    expect(free.color(6), routeSlow);
    expect(free.color(12), routeCruise);
    expect(free.color(18), routeFast);
    expect(free.color(null), routeUnknown);
    expect(free.between(6, 18, .5), routeCruise);
    final benchmark = SpeedScale.forRun(benchmark: true, target: 20);
    expect([benchmark.low, benchmark.mid, benchmark.high], [13, 20, 27]);
    expect(benchmark.between(13, 27, .5), routeCruise);
    expect(SpeedScale.forRun(benchmark: true, target: 0).mid, free.mid);
    expect(free.color(9), Color.lerp(routeSlow, routeCruise, .5));
  });

  test(
    'geometry fits a large history without changing measurements or points',
    () {
      final pts = [
        for (var i = 0; i < 12000; i++) fix(i / 6, math.sin(i / 57) * 10),
      ];
      final track = RunTrack(
        splitLength: 400,
        metres: 7980,
        points: pts,
        splits: [
          {'seconds': 102, 'metres': 400},
        ],
      );
      final samples = pts.map((row) => {...row}).toList();
      final watch = Stopwatch()..start();
      final visual = RouteGeometry.fromRows(track.points);
      expect(visual.sections.single, hasLength(11999));
      // A generous hang guard for shared CI. Phone frame timing is measured separately.
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(track.points, samples);
      expect(track.metres, 7980);
      expect(track.splits, [
        {'seconds': 102, 'metres': 400},
      ]);
    },
  );

  test(
    'one free sample persists with a stable shared identity through backup',
    () async {
      final a = FreeSample.forTrack(catalog, 'mahapolice');
      expect(a.questions, hasLength(3));
      expect(FreeSample.forTrack(catalog, 'up').id, a.id);
      expect(FreeSample.forTrack(catalog, 'army').id, isNot(a.id));
      final state = MemoryRepository();
      final app = AppModel(catalog, state, clock: () => now);
      await app.load();
      expect(app.completedSample(a.id), isEmpty);
      final e = ExamClock(
        'original',
        'Free sample',
        a.questions,
        now,
        3,
        track: 'mahapolice',
        language: 'en',
        sampleId: a.id,
        attemptType: sampleAttempt,
      );
      e.answers[e.active.id] = e.active.answer;
      await app.store('draft', 'exam', e.toJson());
      final resume = ExamClock.restore(app.data('draft', 'exam'));
      expect(resume.sampleId, a.id);
      expect(resume.answers, e.answers);
      final results = await Future.wait([
        app.completeExam(e.id, e.score(1, 0, now)),
        app.completeExam('repeat', {...e.score(1, 0, now), 'id': 'repeat'}),
      ]);
      expect(results.map((v) => v['id']), ['original', 'original']);
      expect(app.data('draft', 'exam'), isEmpty);
      expect(app.records('exam'), hasLength(1));
      expect(app.records(sampleCompletion), hasLength(1));
      final reopened = AppModel(catalog, state, clock: () => now);
      await reopened.load();
      await reopened.setting('language', 'hi');
      expect(reopened.completedSample(a.id)['right'], 1);
      final restore = AppModel(catalog, MemoryRepository(), clock: () => now);
      await restore.load();
      await restore.import(
        await reopened.export(coordinates: false),
        changeProfile: false,
      );
      expect(restore.completedSample(a.id)['id'], e.id);
    },
  );

  test(
    'old result migrates while an unrelated draft remains resumable',
    () async {
      final sample = FreeSample.forTrack(catalog, 'mahapolice');
      final old =
          ExamClock(
              'older',
              'Free sample',
              sample.questions,
              now,
              3,
              track: 'mahapolice',
              attemptType: null,
            ).score(1, 0, now)
            ..remove('attemptType')
            ..remove('sampleId');
      final repository = MemoryRepository();
      final unrelated = ExamClock(
        'other',
        'Daily practice',
        sample.questions,
        now,
        6,
      );
      await repository.apply(
        write: [
          Record('exam', 'older', old),
          Record('draft', 'exam', unrelated.toJson()),
        ],
      );
      final app = AppModel(catalog, repository, clock: () => now);
      await app.load();
      expect(app.completedSample(sample.id)['id'], 'older');
      final rejected = {
        ...old,
        'attemptType': sampleAttempt,
        'sampleId': 'another-set',
      };
      expect(FreeSample.fromAttempt(catalog, rejected), isNull);
      await app.completeExam('older', old);
      expect(app.data('draft', 'exam')['id'], 'other');
      expect(app.records('exam'), hasLength(1));
    },
  );

  test('assessment records valid partial data and separates score sources', () {
    final army = catalog.rules(const Candidate());
    expect(assessmentValue(army.run, '60', minutes: '5'), isNull);
    expect(assessmentValue(army.run, '15.2', minutes: '-1'), isNull);
    final run = assessmentValue(army.run, '30', minutes: '5');
    expect(run, 330);
    final official = calculatedAssessment(
      snapshot: assessmentSnapshot(army),
      at: now,
      values: {'run': run!},
      manualMarks: {'run': 4},
      methods: {},
      note: '',
    );
    expect(official['officialTableMarks'], {'run': 60});
    expect(official['manualMarks'], isEmpty);
    expect(official['partial'], isTrue);
    final maha = catalog.rules(const Candidate(track: 'mahapolice', sex: 'F'));
    expect(
      assessmentValue(maha.events.firstWhere((e) => e.type == 'sprint'), 'NaN'),
      isNull,
    );
    expect(
      assessmentValue(maha.events.firstWhere((e) => e.type == 'throw'), '4,5'),
      4.5,
    );
    final manual = calculatedAssessment(
      snapshot: assessmentSnapshot(maha),
      at: now,
      values: {'run': 239},
      manualMarks: {'run': 18},
      methods: {},
      note: 'Measured track',
    );
    expect(manual['manualMarks'], {'run': 18});
    expect(manual['officialTableMarks'], isEmpty);
    expect(manual['variant'], maha.key);
    expect(recordedEvents(manual).first.metres, 800);
  });

  test(
    'assessment trends require the same version, variant, weight and method',
    () {
      final rules = catalog.rules(
        const Candidate(track: 'mahapolice', sex: 'F'),
      );
      final shot = rules.events.firstWhere((e) => e.type == 'throw');
      final snapshot = assessmentSnapshot(rules);
      EventRule weighted(double kg) => EventRule({...shot.data, 'weight': kg});
      Record assessment(
        String id,
        double? kg,
        String method, {
        String? variant,
      }) => Record('assessment', id, {
        ...snapshot,
        'variant': variant ?? rules.key,
        'at': now.toIso8601String(),
        'values': {shot.id: 4.25},
        'methods': {shot.id: method},
        'events': [
          for (final e in rules.events)
            e.id == shot.id ? {...e.data, 'weight': kg} : e.data,
        ],
      });
      final rows = [
        assessment('match', 4, 'Manual measurement'),
        assessment('other-weight', 5, 'Manual measurement'),
        assessment('no-weight', null, 'Manual measurement'),
        assessment('other-method', 4, 'Official score sheet'),
        assessment(
          'other-variant',
          4,
          'Manual measurement',
          variant: 'another-post',
        ),
        Record('assessment', 'legacy', {
          'at': now.toIso8601String(),
          'values': {shot.id: 9},
        }),
      ];
      expect(eventHistory(rows, rules, shot), isEmpty);
      final compatible = eventHistory(
        rows,
        rules,
        weighted(4),
        method: 'Manual measurement',
      );
      expect(compatible, [(now, 4.25)]);
      expect(eventBest(compatible, shot), 4.25);
      expect(
        comparableEvents(rows, rules).where((e) => e.id == shot.id).length,
        2,
      );
    },
  );
}

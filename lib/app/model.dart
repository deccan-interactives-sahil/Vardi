import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../core/catalog.dart';
import '../core/commerce.dart';
import '../core/repository.dart';
import '../core/platform.dart';
import '../features/profile/migration.dart';
import '../features/preparation/free_sample.dart';
import '../features/training/training.dart';

class AppModel extends ChangeNotifier {
  AppModel(
    this.catalog,
    this.storage, {
    Device? device,
    DateTime Function()? clock,
  }) : device = device ?? Device(),
       clock = clock ?? DateTime.now;
  final api = VardiApi();
  late final billing = VardiBilling(api, device)..addListener(notifyListeners);
  bool get paid => candidate != null && billing.hasPass(candidate!.track);
  final Catalog catalog;
  final Repository storage;
  final Device device;
  final DateTime Function() clock;
  final _records = <String, Record>{};
  List<Session> plan = const [];
  Candidate? get candidate => _records['meta/candidate'] == null
      ? null
      : Candidate.fromJson(_records['meta/candidate']!.data);
  TrackRules get rules => catalog.rules(candidate ?? const Candidate());
  DateTime get today => indiaDay(clock());
  String get locale => data('meta', 'language')['value'] as String? ?? 'en';
  String get theme => data('meta', 'theme')['value'] as String? ?? 'system';
  bool get voice => data('meta', 'voice')['value'] == true;
  int get tab => (data('meta', 'tab')['value'] as int? ?? 0).clamp(0, 4);
  Json data(String kind, String id) => _records['$kind/$id']?.data ?? {};
  List<Record> records(String kind) {
    final rows = _records.values.where((r) => r.kind == kind).toList();
    rows.sort(
      (a, b) => '${b.data['at'] ?? b.data['date'] ?? ''}'.compareTo(
        '${a.data['at'] ?? a.data['date'] ?? ''}',
      ),
    );
    return rows;
  }

  Future<void> load() async {
    await billing.load();
    for (final r in await storage.list()) {
      _records[r.key] = r;
    }
    if (candidate == null) {
      try {
        final legacy = await device.legacyProfile();
        if (legacy != null) {
          final updates = migrateLegacy(
            object(jsonDecode(legacy)),
            catalog,
            mode: 'device',
          );
          await change(write: updates, refresh: false);
        }
      } catch (_) {
        /* An explicit backup import remains available. */
      }
    }
    final completions = _sampleMigrations(records('exam'));
    final finishedDraft = _finishedSampleDraft(completions);
    if (completions.isNotEmpty || finishedDraft) {
      await change(
        write: completions,
        delete: [if (finishedDraft) ('draft', 'exam')],
        refresh: false,
      );
    }
    refreshPlan();
    unawaited(restoreReminders());
  }

  Future<void> restoreReminders() => device.restoreReminders([
    for (final row in records('calendar'))
      if (row.data['reminder'] == true && civilDate(row.data['date']) != null)
        {'id': row.id, 'title': row.data['title'], 'date': row.data['date']},
  ]);

  void refreshPlan() {
    final p = candidate;
    if (p?.start == null) {
      plan = const [];
      return;
    }
    final stored = data('plan', p!.revision)['sessions'];
    if (stored is List) {
      try {
        plan = objects(stored).map(Session.fromJson).toList();
        if (plan.isNotEmpty) return;
      } catch (_) {
        /* Reproduce the current plan if its stored snapshot is unreadable. */
      }
    }
    plan = const TrainingPlanner().generate(p, catalog.rules(p), p.start!);
  }

  Future<void> change({
    List<Record> write = const [],
    List<(String, String)> delete = const [],
    bool refresh = true,
  }) async {
    await storage.apply(write: write, delete: delete);
    for (final (kind, id) in delete) {
      _records.remove('$kind/$id');
    }
    for (final r in write) {
      if (r.kind != 'route') _records[r.key] = r;
    }
    if (refresh) notifyListeners();
  }

  Future<void>? _examWrites;

  Json completedSample(String setId) {
    final id = data(sampleCompletion, setId)['examId'];
    return id is String ? data('exam', id) : {};
  }

  Record _sampleRecord(String setId, String examId, Json result) =>
      Record(sampleCompletion, setId, {'examId': examId, 'at': result['at']});

  bool _finishedSampleDraft(Iterable<Record> completions) {
    final id = FreeSample.fromAttempt(catalog, data('draft', 'exam'));
    return id != null &&
        (completedSample(id).isNotEmpty ||
            completions.any((record) => record.id == id));
  }

  List<Record> _sampleMigrations(Iterable<Record> exams) {
    final sorted = exams.toList()
      ..sort((a, b) => '${a.data['at']}'.compareTo('${b.data['at']}'));
    final migrated = <String, Record>{};
    for (final exam in sorted) {
      final id = FreeSample.fromAttempt(catalog, exam.data);
      if (id != null &&
          time(exam.data['at']) != null &&
          completedSample(id).isEmpty) {
        migrated.putIfAbsent(id, () => _sampleRecord(id, exam.id, exam.data));
      }
    }
    return migrated.values.toList();
  }

  Future<Json> completeExam(String id, Json result) {
    Future<Json> commit() async {
      final sampleId = FreeSample.fromAttempt(catalog, result);
      final existing = sampleId == null
          ? data('exam', id)
          : completedSample(sampleId);
      final removeDraft = data('draft', 'exam')['id'] == id;
      if (existing.isNotEmpty) {
        if (removeDraft) await remove('draft', 'exam');
        return existing;
      }
      await change(
        write: [
          Record('exam', id, result),
          if (sampleId != null) _sampleRecord(sampleId, id, result),
        ],
        delete: [if (removeDraft) ('draft', 'exam')],
      );
      return result;
    }

    final operation = _examWrites?.then((_) => commit()) ?? commit();
    final tail = operation.then((_) {}, onError: (Object _) {});
    _examWrites = tail;
    unawaited(
      tail.then((_) {
        if (identical(_examWrites, tail)) _examWrites = null;
      }),
    );
    return operation;
  }

  Future<void> setting(String id, Object? value) => change(
    write: [
      Record('meta', id, {'value': value}),
    ],
  );
  Future<void> store(String kind, String id, Json payload) =>
      change(write: [Record(kind, id, payload)]);
  Future<void> remove(String kind, String id) => change(delete: [(kind, id)]);
  bool done(Session s) => data('completion', s.id).isNotEmpty;
  Session? get todaySession => plan.where((s) => s.date == today).firstOrNull;
  Session? get nextSession => plan
      .where((s) => !s.date.isBefore(today) && !s.rest && !done(s))
      .firstOrNull;
  List<Session> get thisWeek {
    final week = todaySession?.week ?? nextSession?.week;
    return plan.where((s) => s.week == week && !s.rest).toList();
  }

  DateTime? get trialEnd => time(data('meta', 'trial')['end']);
  bool get trialActive => trialEnd != null && !today.isAfter(trialEnd!);
  bool freeSession(Session session) =>
      trialActive &&
      plan.where((s) => !s.rest).take(3).any((s) => s.id == session.id);

  Future<void> saveCandidate(Candidate draft) async {
    final before = candidate;
    final p = draft.update({
      'start': today.toIso8601String(),
      'revision': clock().microsecondsSinceEpoch.toString(),
    });
    final generated = const TrainingPlanner().generate(
      p,
      catalog.rules(p),
      today,
    );
    final trialSessions = generated.where((s) => !s.rest).take(3).toList();
    final minimum = today.add(const Duration(days: 2));
    final end =
        trialSessions.isNotEmpty && trialSessions.last.date.isAfter(minimum)
        ? trialSessions.last.date
        : minimum;
    await change(
      refresh: false,
      write: [
        Record('meta', 'candidate', p.toJson()),
        const Record('meta', 'tab', {'value': 0}),
        Record('plan', p.revision, {
          'at': clock().toIso8601String(),
          'sessions': generated.map((s) => s.toJson()).toList(),
        }),
        if (before == null && trialEnd == null)
          Record('meta', 'trial', {
            'end': dayKey(end),
            'started': dayKey(today),
          }),
      ],
    );
    plan = generated;
    notifyListeners();
  }

  Future<void> finishWorkout(
    WorkoutClock workout, {
    required int effort,
    required int fatigue,
    required bool pain,
  }) async {
    if (data('completion', workout.session.id).isNotEmpty) {
      await remove('draft', 'workout');
      return;
    }
    final at = clock().toIso8601String();
    final recentSession = plan
        .where(
          (s) =>
              !s.rest &&
              s.date.isBefore(today) &&
              today.difference(s.date).inDays <= 7,
        )
        .toList();
    final p = candidate;
    final latest = records('assessment')
        .where(
          (r) =>
              r.data['track'] == p?.track &&
              number(r.data['metres']) == rules.run.metres,
        )
        .firstOrNull;
    final workload = adapt(
      scheduled: recentSession.length,
      completed: recentSession.where(done).length,
      effort: effort,
      fatigue: fatigue,
      pain: pain,
      recent: number(object(latest?.data['values'])['run']),
      baseline: p?.base['run'],
    );
    await change(
      write: [
        Record('completion', workout.session.id, {
          'at': at,
          'session': workout.session.id,
          'title': workout.session.kind,
          'sets': workout.completed,
          'durationSeconds': workout.totalSeconds(clock()).clamp(0, 14400),
        }),
        Record('checkin', workout.session.id, {
          'at': at,
          'effort': effort,
          'fatigue': fatigue,
          'pain': pain,
          'reason': workload.reason,
          'multiplier': workload.multiplier,
        }),
      ],
      delete: [('draft', 'workout')],
    );
  }

  Future<void> acceptWorkload() async {
    final p = candidate;
    final report = records('checkin').firstOrNull;
    final rate = number(report?.data['multiplier']);
    if (p?.start == null ||
        report == null ||
        rate == null ||
        rate >= 1 ||
        rate < 0 ||
        report.data['applied'] == true)
      return;
    final revised = const TrainingPlanner().generate(
      p!,
      rules,
      p.start!,
      workload: Workload(rate, ''),
    );
    final previous = {for (final s in plan) s.id: s};
    final nextRecovery = today.add(Duration(days: rate == 0 ? 2 : 7));
    final generated = {for (final s in revised) s.id: s};
    final proposed = [
      for (final s in previous.values)
        if (s.date.isAfter(today) &&
            !s.date.isAfter(nextRecovery) &&
            !done(s) &&
            generated.containsKey(s.id))
          generated[s.id]!.on(s.date)
        else
          s,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final at = clock().toIso8601String();
    await change(
      refresh: false,
      write: [
        Record('plan', '${p.revision}:$at', {
          'at': at,
          'sessions': plan.map((s) => s.toJson()).toList(),
        }),
        Record('plan', p.revision, {
          'at': at,
          'sessions': proposed.map((s) => s.toJson()).toList(),
        }),
        Record('checkin', report.id, {...report.data, 'applied': true}),
      ],
    );
    plan = proposed;
    notifyListeners();
  }

  (Session, Session)? get missedMove {
    final check = records('checkin').firstOrNull?.data ?? {};
    return missedSessionMove(
      plan,
      today,
      done,
      testDate: candidate?.testDate,
      recoveryRequired:
          data('draft', 'workout').isNotEmpty ||
          check['pain'] == true ||
          (number(check['fatigue']) ?? 0) >= 7,
    );
  }

  Future<bool> rescheduleMissed(String sessionId) async {
    final p = candidate, move = missedMove;
    if (p == null || move == null || move.$1.id != sessionId) return false;
    final (missed, slot) = move;
    final updated = [
      for (final s in plan)
        if (s.id == missed.id)
          s.on(slot.date)
        else if (s.id == slot.id)
          s.on(missed.date)
        else
          s,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final at = clock().toIso8601String();
    await change(
      refresh: false,
      write: [
        Record('plan', '${p.revision}:move:$at', {
          'at': at,
          'sessions': plan.map((s) => s.toJson()).toList(),
        }),
        Record('plan', p.revision, {
          'at': at,
          'sessions': updated.map((s) => s.toJson()).toList(),
          'reason': 'Missed session moved to an available recovery slot',
        }),
      ],
    );
    plan = updated;
    notifyListeners();
    return true;
  }

  Future<int> import(Uint8List bytes, {required bool changeProfile}) =>
      importPreview(
        inspectBackup(bytes, catalog),
        changeProfile: changeProfile,
      );

  Future<int> importPreview(
    BackupPreview backup, {
    required bool changeProfile,
  }) async {
    final rows = {for (final row in backup.records) row.key: row};
    final changes = <Record>[];
    for (final r in rows.values) {
      if (r.kind == 'meta' &&
          const ['candidate', 'language', 'theme', 'voice'].contains(r.id)) {
        if ((changeProfile || candidate == null) &&
            jsonEncode(data(r.kind, r.id)) != jsonEncode(r.data))
          changes.add(r);
      } else if (r.kind == 'route') {
        final recorded = await storage.get('route', r.id);
        if (objects(recorded?.data['points']).isNotEmpty) continue;
        final run = data('run', r.id);
        if (run.isEmpty && !rows.containsKey('run/${r.id}')) continue;
        changes.add(r);
        if (run['legacyRouteMissing'] == true) {
          changes.add(
            Record('run', r.id, {...run, 'legacyRouteMissing': false}),
          );
        }
      } else if (r.kind != sampleCompletion && !_records.containsKey(r.key)) {
        changes.add(r);
      }
    }
    final completions = _sampleMigrations(
      changes.where((r) => r.kind == 'exam'),
    );
    changes.addAll(completions);
    final finishedDraft = _finishedSampleDraft(completions);
    if (changes.isEmpty && !finishedDraft) return 0;
    await change(
      write: changes,
      delete: [if (finishedDraft) ('draft', 'exam')],
      refresh: false,
    );
    refreshPlan();
    notifyListeners();
    if (changes.any((r) => r.kind == 'calendar')) unawaited(restoreReminders());
    return changes.length;
  }

  Future<Uint8List> export({required bool coordinates}) async {
    final records = await storage.list(routes: coordinates);
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': 'vardi-flutter',
          'version': 1,
          'records': [
            for (final r in records)
              if (portableKinds.contains(r.kind) && r.kind != 'draft' ||
                  r.kind == 'meta' &&
                      const [
                        'candidate',
                        'language',
                        'theme',
                        'voice',
                      ].contains(r.id))
                {
                  'kind': r.kind,
                  'id': r.id,
                  'data': r.kind == 'run' ? portableRun(r.data) : r.data,
                },
          ],
        }),
      ),
    );
  }
}

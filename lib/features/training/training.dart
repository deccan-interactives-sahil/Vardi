import 'dart:math' as math;
import '../../core/catalog.dart';

class Exercise {
  const Exercise(
    this.code, {
    this.seconds = 0,
    this.reps = 0,
    this.sets = 1,
    this.rest = 0,
    this.metres = 0,
  });
  final String code;
  final int seconds, reps, sets, rest, metres;
  int get estimate =>
      (seconds == 0 ? reps * 4 + 20 : seconds) * sets + (sets - 1) * rest;
  Json toJson() => {
    'code': code,
    'seconds': seconds,
    'reps': reps,
    'sets': sets,
    'rest': rest,
    'metres': metres,
  };
  factory Exercise.fromJson(Json json) => Exercise(
    json['code'] as String,
    seconds: json['seconds'] as int,
    reps: json['reps'] as int,
    sets: json['sets'] as int,
    rest: json['rest'] as int,
    metres: json['metres'] as int,
  );
}

class Session {
  const Session(
    this.id,
    this.date,
    this.week,
    this.phase,
    this.kind,
    this.drills,
    this.intensity,
  );
  final String id, phase, kind, intensity;
  final DateTime date;
  final int week;
  final List<Exercise> drills;
  int get minutes =>
      (drills.fold<int>(0, (n, d) => n + d.estimate) / 60).ceil();
  bool get rest => kind == 'Rest and mobility';
  Session on(DateTime day) =>
      Session(id, day, week, phase, kind, drills, intensity);
  Json toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'week': week,
    'phase': phase,
    'kind': kind,
    'intensity': intensity,
    'drills': drills.map((d) => d.toJson()).toList(),
  };
  factory Session.fromJson(Json json) => Session(
    json['id'] as String,
    DateTime.parse(json['date'] as String),
    json['week'] as int,
    json['phase'] as String,
    json['kind'] as String,
    objects(json['drills']).map(Exercise.fromJson).toList(),
    json['intensity'] as String,
  );
}

class Workload {
  const Workload(this.multiplier, this.reason);
  final double multiplier;
  final String reason;
}

Workload adapt({
  required int scheduled,
  required int completed,
  int? effort,
  int? fatigue,
  bool pain = false,
  double? recent,
  double? baseline,
}) {
  if (pain) return const Workload(0, 'Recovery only after reported pain');
  if ((fatigue ?? 0) >= 7 || (effort ?? 0) >= 8) {
    return const Workload(.65, 'Reduced workload after a hard check-in');
  }
  if (scheduled >= 2 && completed / scheduled < .5) {
    return const Workload(.8, 'Reduced workload after missed sessions');
  }
  if (recent != null &&
      baseline != null &&
      baseline > 0 &&
      recent > baseline * 1.08) {
    return const Workload(.85, 'Reduced workload after a slower benchmark');
  }
  return const Workload(1, 'Planned workload');
}

class TrainingPlanner {
  const TrainingPlanner();

  List<Session> generate(
    Candidate p,
    TrackRules rules,
    DateTime start, {
    Workload workload = const Workload(1, ''),
  }) {
    final date = indiaDay(start);
    final testDay = p.testDate == null ? null : indiaDay(p.testDate!);
    final available = testDay?.difference(date).inDays;
    final days = available == null || available <= 0
        ? p.weeks * 7
        : math.min(p.weeks * 7, available);
    final weeks = (days / 7).ceil();
    final run = rules.run;
    final baseline = p.base['run'];
    final reference = run.conditioning;
    final walkRun =
        p.experience == 0 &&
        (baseline == null || reference == null || baseline > 1.35 * reference);
    final selectedDays = switch (p.days) {
      3 => [0, 2, 4],
      4 => [0, 1, 3, 5],
      5 => [0, 1, 2, 4, 5],
      _ => [0, 1, 2, 3, 4, 5],
    };
    const warm = Exercise('Warm up', seconds: 300),
        cool = Exercise('Cool down', seconds: 240);
    final plan = <Session>[];
    for (var index = 0; index < days; index++) {
      final week = index ~/ 7 + 1;
      final day = index % 7;
      final slot = selectedDays.indexOf(day);
      final deload = week % 4 == 0 && week < weeks;
      final phase = week == weeks
          ? 'Taper'
          : week <= (weeks * .35).ceil()
          ? 'Base'
          : week <= (weeks * .78).ceil()
          ? 'Build'
          : 'Peak';
      final volume =
          (p.experience == 0
              ? .8
              : p.experience == 1
              ? .9
              : 1.0) *
          (deload || phase == 'Taper' ? .7 : 1.0) *
          workload.multiplier;
      final length = (p.minutes * 60 - warm.seconds - cool.seconds).clamp(
        550,
        3000,
      );
      final easy = (length * volume * (.72 + math.min(.25, (week - 1) * .025)))
          .round();
      final intensity = phase == 'Taper' || deload || workload.multiplier < .9
          ? 'Easy'
          : 'Moderate';
      final count = ((week >= 4 ? 4 : 3) * volume).round().clamp(1, 4);
      var name = 'Rest and mobility';
      var drills = const [Exercise('Easy mobility', seconds: 480)];
      if (slot >= 0 && days - index > 2 && workload.multiplier > 0) {
        if (slot == 0) {
          if (week % 4 == 0 &&
              !deload &&
              p.experience > 0 &&
              workload.multiplier == 1) {
            name = 'Benchmark practice';
            drills = [
              warm,
              Exercise(
                'Timed benchmark',
                seconds: math.min(
                  length,
                  (baseline ?? reference ?? 600).round(),
                ),
                metres: math.min(5000, run.metres?.round() ?? 1600),
              ),
              cool,
            ];
          } else {
            name = phase == 'Base' ? 'Run and walk' : 'Interval run';
            final work = walkRun ? 60 : 90 + math.min(60, (week - 1) * 6);
            final rounds = math.min(
              (length / (work + 90)).floor().clamp(2, 8),
              (3 + week ~/ 2),
            );
            drills = [
              warm,
              Exercise(
                walkRun ? 'Easy run' : 'Steady intervals',
                seconds: work.toInt(),
                sets: (rounds * volume).round().clamp(2, 8),
                rest: 90,
              ),
              cool,
            ];
          }
        } else if (slot == selectedDays.length - 1 ||
            slot == 2 && selectedDays.length > 4) {
          name = 'Easy endurance';
          drills = [
            warm,
            Exercise(
              walkRun ? 'Run and walk' : 'Easy run',
              seconds: math.max(300, easy).toInt(),
            ),
            cool,
          ];
        } else {
          name = slot.isOdd ? 'Strength and control' : 'Event technique';
          final localPolice = p.track == 'mahapolice';
          final technique = localPolice && slot == 1;
          if (technique) name = 'Sprint technique';
          final strength = [
            if (technique)
              Exercise(
                'Controlled acceleration',
                reps: 1,
                metres: 20,
                sets: math.min(4, count),
                rest: 60,
              ),
            if (localPolice && p.supervised && slot != 1)
              const Exercise('Supervised shot-put technique', seconds: 180),
            Exercise(
              p.equipment &&
                      rules.events.any(
                        (e) => ['pullup', 'chinup'].contains(e.id),
                      )
                  ? 'Supported pull-up'
                  : 'Incline push-up',
              reps: 5 + p.experience * 2,
              sets: count,
              rest: 55,
            ),
            Exercise(
              'Bodyweight squat',
              reps: 8 + p.experience * 3,
              sets: count,
              rest: 45,
            ),
            Exercise(
              'Plank',
              seconds: 20 + p.experience * 10,
              sets: count,
              rest: 35,
            ),
            if (!localPolice && rules.events.any((e) => e.id == 'sprint'))
              const Exercise('Relaxed strides', reps: 2, metres: 40, rest: 60),
            if (!localPolice &&
                p.supervised &&
                rules.events.any((e) => e.id == 'shot'))
              const Exercise('Supervised event practice', seconds: 180),
          ];
          drills = [warm, ...strength, cool];
          while (drills.length > 3 &&
              drills.fold<int>(0, (n, x) => n + x.estimate) > p.minutes * 60) {
            drills.removeAt(drills.length - 2);
          }
        }
      }
      plan.add(
        Session(
          '${p.revision}:w$week-$day',
          date.add(Duration(days: index)),
          week,
          deload ? 'Recovery' : phase,
          name,
          drills,
          name == 'Rest and mobility' ? 'Recovery' : intensity,
        ),
      );
    }
    return plan;
  }
}

/// Move an existing session into one nearby recovery slot without adding volume.
(Session, Session)? missedSessionMove(
  List<Session> plan,
  DateTime today,
  bool Function(Session) completed, {
  DateTime? testDate,
  bool recoveryRequired = false,
}) {
  if (recoveryRequired) return null;
  final week = plan.where((s) => s.date == today).firstOrNull?.week;
  final byDate = {for (final s in plan) s.date: s};
  final missed = plan.reversed
      .where(
        (s) =>
            s.week == week &&
            !s.rest &&
            !completed(s) &&
            s.date.isBefore(today) &&
            today.difference(s.date).inDays <= 3,
      )
      .firstOrNull;
  if (missed == null) return null;
  bool hard(Session? s) =>
      s != null &&
      (s.kind == 'Benchmark practice' ||
          s.kind == 'Interval run' ||
          s.kind == 'Sprint technique');
  for (final slot in plan.where(
    (s) => s.week == week && s.rest && !completed(s) && !s.date.isBefore(today),
  )) {
    if (testDate != null && testDate.difference(slot.date).inDays <= 2)
      continue;
    Session? neighbour(int delta) {
      final row = byDate[slot.date.add(Duration(days: delta))];
      return row == null || row.rest || row.id == missed.id ? null : row;
    }

    final before = neighbour(-1), after = neighbour(1);
    if (before != null && after != null ||
        before != null && neighbour(-2) != null ||
        after != null && neighbour(2) != null ||
        hard(missed) && (hard(before) || hard(after)))
      continue;
    return (missed, slot);
  }
  return null;
}

class WorkoutClock {
  WorkoutClock(
    this.session,
    this.at, {
    this.index = 0,
    this.set = 1,
    this.rest = false,
    this.elapsed = 0,
    this.started,
    this.completed = 0,
    this.finishedSeconds = 0,
    this.finished = false,
  });
  final Session session;
  final DateTime at;
  int index, set, elapsed, completed;
  int finishedSeconds;
  bool rest, finished;
  DateTime? started;
  Exercise get exercise => session.drills[index];
  int get limit => rest ? exercise.rest : exercise.seconds;
  int seconds(DateTime now) =>
      elapsed +
      (started == null ? 0 : math.max(0, now.difference(started!).inSeconds));
  int remaining(DateTime now) => math.max(0, limit - seconds(now));
  int totalSeconds(DateTime now) =>
      finishedSeconds + (finished ? 0 : seconds(now));

  void pause(DateTime now) {
    elapsed = seconds(now);
    started = null;
  }

  void play(DateTime now) => started ??= now;
  void next(DateTime now, {bool skip = false}) {
    if (finished) return;
    final running = started != null;
    final spent = seconds(now);
    finishedSeconds += limit > 0 ? math.min(limit, spent) : spent;
    elapsed = 0;
    if (skip) {
      _nextExercise();
    } else if (rest) {
      rest = false;
      set++;
    } else if (set < exercise.sets) {
      completed++;
      if (exercise.rest > 0) {
        rest = true;
      } else {
        set++;
      }
    } else {
      completed++;
      _nextExercise();
    }
    started = running && !finished ? now : null;
  }

  void _nextExercise() {
    rest = false;
    if (index + 1 == session.drills.length) {
      finished = true;
    } else {
      index++;
      set = 1;
    }
  }

  bool tick(DateTime now) {
    if (started == null || finished || limit == 0 || remaining(now) > 0)
      return false;
    next(now);
    return true;
  }

  Json toJson(DateTime now) => {
    'session': session.toJson(),
    'at': at.toIso8601String(),
    'index': index,
    'set': set,
    'elapsed': seconds(now),
    'completed': completed,
    'finishedSeconds': finishedSeconds,
    'rest': rest,
    'finished': finished,
  };
  factory WorkoutClock.restore(Json json) => WorkoutClock(
    Session.fromJson(object(json['session'])),
    DateTime.parse(json['at'] as String),
    index: json['index'] as int,
    set: json['set'] as int,
    elapsed: json['elapsed'] as int,
    completed: json['completed'] as int,
    finishedSeconds: json['finishedSeconds'] as int? ?? 0,
    rest: json['rest'] as bool,
    finished: json['finished'] as bool,
  );
}

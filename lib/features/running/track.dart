import 'dart:math' as math;
import '../../core/catalog.dart';

const maxGpsAccuracy = 30.0;
const goodGpsAccuracy = 15.0;

double distanceMetres(double la, double lo, double lb, double lp) {
  const rad = math.pi / 180;
  final a =
      math.pow(math.sin((lb - la) * rad / 2), 2) +
      math.cos(la * rad) *
          math.cos(lb * rad) *
          math.pow(math.sin((lp - lo) * rad / 2), 2);
  return 12742000 * math.asin(math.sqrt(a.clamp(0, 1)));
}

class Fix {
  const Fix(this.la, this.lo, this.at, this.accuracy, this.speed);
  final double la, lo;
  final int at;
  final double? accuracy, speed;
  static Fix? read(Json json) {
    final la = number(json['la']),
        lo = number(json['lo']),
        at = number(json['t']);
    if (la == null ||
        lo == null ||
        at == null ||
        la.abs() > 90 ||
        lo.abs() > 180 ||
        at < 0)
      return null;
    final a = number(json['a']), sp = number(json['speed']);
    return Fix(
      la,
      lo,
      at.toInt(),
      a != null && a > 0 ? a : null,
      sp != null && sp >= 0 && sp <= 12 ? sp : null,
    );
  }

  double to(Fix p) => distanceMetres(la, lo, p.la, p.lo);

  Json toJson() => {'la': la, 'lo': lo, 't': at, 'a': accuracy, 'speed': speed};
}

enum IntervalPhase { work, recovery, complete }

class IntervalPreset {
  const IntervalPreset(this.rounds, this.work, this.recovery);

  static const options = [
    IntervalPreset(4, 60, 90),
    IntervalPreset(6, 30, 60),
    IntervalPreset(5, 120, 120),
  ];

  final int rounds, work, recovery;
  int get duration => rounds * work + (rounds - 1) * recovery;

  ({IntervalPhase phase, int round, int remaining}) at(num elapsed) {
    final seconds = elapsed.isFinite ? math.max(0, elapsed.floor()) : 0;
    if (seconds >= duration) {
      return (phase: IntervalPhase.complete, round: rounds, remaining: 0);
    }
    final lap = work + recovery;
    final offset = seconds % lap;
    return (
      phase: offset < work ? IntervalPhase.work : IntervalPhase.recovery,
      round: seconds ~/ lap + 1,
      remaining: (offset < work ? work : lap) - offset,
    );
  }

  Json toJson() => {'rounds': rounds, 'work': work, 'recovery': recovery};

  static IntervalPreset fromJson(Json json) =>
      options
          .where(
            (preset) =>
                preset.rounds == json['rounds'] &&
                preset.work == json['work'] &&
                preset.recovery == json['recovery'],
          )
          .firstOrNull ??
      options.first;
}

class RunTrack {
  RunTrack({
    required this.splitLength,
    this.metres = 0,
    this.moving = 0,
    List<Json>? points,
    List<Json>? splits,
  }) : points = points ?? [],
       splits = splits ?? [];
  final int splitLength;
  final List<Json> points, splits;
  double metres, moving;
  double? accuracy, speed;
  String quality = 'Searching';
  Fix? _good, _anchor, _candidate, _jump;
  int? latest, _speedTime;
  bool weak = false;
  double splitTime = 0;

  // A checkpoint can be followed by additional fixes in the native journal.
  // Restoring the filter's anchor preserves the first valid measured edge.
  Json snapshotFilter() => {
    'good': _good?.toJson(),
    'anchor': _anchor?.toJson(),
    'candidate': _candidate?.toJson(),
    'jump': _jump?.toJson(),
    'speedTime': _speedTime,
    'speed': speed,
    'accuracy': accuracy,
    'quality': quality,
    'weak': weak,
  };

  void restoreFilter(Json data) {
    Fix? point(String key) {
      final fix = Fix.read(object(data[key]));
      return fix?.accuracy == null ? null : fix;
    }

    _good = point('good');
    _anchor = point('anchor');
    _candidate = point('candidate');
    _jump = point('jump');
    _speedTime = number(data['speedTime'])?.toInt();
    speed = number(data['speed']);
    accuracy = number(data['accuracy']);
    quality = data['quality'] as String? ?? 'Searching';
    weak = data['weak'] == true;
  }

  void segment() {
    _good = null;
    _anchor = null;
    _candidate = null;
    _jump = null;
    _speedTime = null;
    speed = null;
    weak = false;
    quality = 'Searching';
  }

  bool ingest(
    Fix p, {
    required int from,
    required int now,
    required double offset,
  }) {
    if (p.at < from || p.at > now + 2000 || (latest != null && p.at <= latest!))
      return false;
    latest = p.at;
    final a = p.accuracy;
    accuracy = a;
    if (a == null || a > goodGpsAccuracy) weak = true;
    if (a == null || a > maxGpsAccuracy) {
      quality = 'Weak signal';
      _candidate = null;
      _jump = null;
      return false;
    }
    quality = a > goodGpsAccuracy ? 'Fair signal' : 'Good signal';
    final good = _good, anchor = _anchor;
    if (good == null || anchor == null || p.at - good.at > 15000) {
      speed = null;
      _speed(p, p.speed);
      _point(p, breakBefore: true);
      return true;
    }
    final sensor = p.speed;
    final allowed = sensor == null
        ? 12.0
        : math.min(12.0, math.max(4.0, sensor + 3.5));
    double uncertainty(Fix q) => math.sqrt(math.pow(q.accuracy!, 2) + a * a);
    final dt = (p.at - good.at) / 1000;
    if (good.to(p) > dt * allowed + math.max(5, uncertainty(good) * .65)) {
      final jump = _jump;
      if (jump != null &&
          p.at - jump.at <= 6000 &&
          jump.to(p) <= (p.at - jump.at) / 1000 * allowed + uncertainty(jump)) {
        speed = null;
        _speed(p, sensor);
        _point(p, breakBefore: true);
        return true;
      }
      _jump = p;
      _candidate = null;
      quality = 'Checking fix';
      weak = true;
      return false;
    }
    _good = p;
    _jump = null;
    final delta = anchor.to(p);
    final noise = uncertainty(anchor);
    if (sensor != null && sensor <= .35) {
      _candidate = null;
      _speed(p, 0);
      if (delta > math.max(12, noise * 1.2)) _point(p, breakBefore: true);
      return false;
    }
    final confirmed = sensor != null && sensor >= .65;
    final gate = math.max(2.5, noise * (confirmed ? 0.45 : 0.85));
    if (delta < gate) {
      _candidate = null;
      if (confirmed) {
        _speed(p, sensor);
      } else if (p.at - anchor.at >= 5000) {
        _speed(p, 0);
      }
      return false;
    }
    if (!confirmed) {
      final candidate = _candidate;
      if (candidate == null ||
          p.at - candidate.at > 6500 ||
          candidate.to(p) > delta ||
          delta < anchor.to(candidate) + math.max(1, gate * .15)) {
        _candidate = p;
        return false;
      }
    }
    final duration = (p.at - anchor.at) / 1000;
    if (duration <= 0) return false;
    final measured = math.min(12.0, delta / duration);
    _speed(p, confirmed ? sensor * .7 + measured * .3 : measured);
    final before = metres;
    metres += delta;
    moving += math.min(duration, 15);
    double next = (splits.length + 1) * splitLength.toDouble();
    while (next <= metres && splits.length < 5000) {
      final time =
          offset +
          (anchor.at - from) / 1000 +
          duration * ((next - before) / delta).clamp(0, 1);
      splits.add({
        'metres': next,
        'seconds': math.max(0, time - splitTime),
        'elapsed': time,
      });
      splitTime = time;
      next += splitLength;
    }
    _point(p, breakBefore: false);
    return true;
  }

  void _speed(Fix p, double? newSpeed) {
    if (newSpeed == null) return;
    final dt = _speedTime == null ? 10 : (p.at - _speedTime!) / 1000;
    speed = speed == null || dt > 7
        ? newSpeed
        : speed! + (newSpeed - speed!) * (1 - math.exp(-dt / 2.2));
    _speedTime = p.at;
  }

  void _point(Fix p, {required bool breakBefore}) {
    points.add({
      'la': p.la,
      'lo': p.lo,
      't': p.at,
      'a': p.accuracy,
      'spd': speed == null ? null : speed! * 3.6,
      'gap': breakBefore && points.isNotEmpty,
      'weak': !breakBefore && weak,
    });
    _anchor = p;
    _good = p;
    _jump = null;
    _candidate = null;
    weak = false;
  }
}

class RunSession {
  RunSession(
    this.id,
    this.created,
    this.mode,
    this.targetMetres,
    this.targetSeconds,
    this.track, {
    IntervalPreset? interval,
  }) : interval = mode == 'Interval'
           ? interval ?? IntervalPreset.options.first
           : null;
  final String id, mode;
  final DateTime created;
  final double targetMetres;
  final int targetSeconds;
  final RunTrack track;
  final IntervalPreset? interval;
  double saved = 0;
  int? activeFrom;
  bool recovered = false;
  bool get active => activeFrom != null;
  double elapsed(DateTime now) =>
      saved +
      (activeFrom == null
          ? 0
          : math.max(0, (now.millisecondsSinceEpoch - activeFrom!) / 1000));
  void resume(DateTime now) {
    activeFrom = now.millisecondsSinceEpoch;
    track.segment();
    track.latest = null;
    track.accuracy = null;
  }

  void pause(DateTime now) {
    saved = elapsed(now);
    activeFrom = null;
    track.segment();
  }

  bool ingest(Json raw, DateTime now) {
    final fix = Fix.read(raw), from = activeFrom;
    final captured = number(raw['clock'])?.toInt();
    if (fix != null &&
        captured != null &&
        (captured < fix.at || captured - fix.at > 15000))
      return false;
    return fix == null || from == null
        ? false
        : track.ingest(
            fix,
            from: from,
            now: captured ?? now.millisecondsSinceEpoch,
            offset: saved,
          );
  }

  Json checkpoint() => {
    'id': id,
    'at': created.toIso8601String(),
    'mode': mode,
    'target': targetMetres,
    'targetSeconds': targetSeconds,
    'splitLength': track.splitLength,
    'seconds': saved,
    'activeFrom': activeFrom,
    'metres': track.metres,
    'moving': track.moving,
    'points': List<Json>.of(track.points),
    'splits': List<Json>.of(track.splits),
    'last': track.latest,
    'splitTime': track.splitTime,
    'filter': track.snapshotFilter(),
    if (interval != null) 'interval': interval!.toJson(),
  };
  factory RunSession.restore(Json j) {
    final track = RunTrack(
      splitLength: j['splitLength'] as int,
      metres: number(j['metres']) ?? 0,
      moving: number(j['moving']) ?? 0,
      points: objects(j['points']),
      splits: objects(j['splits']),
    );
    track.latest = j['last'] as int?;
    track.splitTime = number(j['splitTime']) ?? 0;
    track.restoreFilter(object(j['filter']));
    return RunSession(
        j['id'] as String,
        DateTime.parse(j['at'] as String),
        j['mode'] as String,
        number(j['target']) ?? 1600,
        j['targetSeconds'] as int,
        track,
        interval: IntervalPreset.fromJson(object(j['interval'])),
      )
      ..saved = number(j['seconds']) ?? 0
      ..activeFrom = j['activeFrom'] as int?
      ..recovered = true;
  }
  Json result(DateTime now) => {
    'at': created.toIso8601String(),
    'mode': mode,
    'source': 'gps',
    'metres': track.metres,
    'seconds': elapsed(now),
    'moving': track.moving,
    'target': targetMetres,
    'targetSeconds': targetSeconds,
    'splits': track.splits,
    'recovered': recovered,
    if (interval != null) 'interval': interval!.toJson(),
  };
}

String elapsedText(num seconds) {
  final s = seconds.isFinite ? seconds.floor().clamp(0, 359999) : 0;
  final h = s ~/ 3600;
  return '${h > 0 ? '$h:' : ''}${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

String paceText(num seconds, num metres) =>
    metres < 5 || seconds <= 0 ? '—' : elapsedText(seconds * 1000 / metres);

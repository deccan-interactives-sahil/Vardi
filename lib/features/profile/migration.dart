import 'dart:convert';
import 'dart:typed_data';
import '../../core/catalog.dart';
import '../../core/repository.dart';
import '../preparation/assessment.dart';
import '../preparation/exams.dart';
import '../preparation/free_sample.dart';
import '../training/training.dart';

const portableKinds = {
  'run',
  'route',
  'assessment',
  'completion',
  'check',
  'exam',
  sampleCompletion,
  'bookmark',
  'calendar',
  'checkin',
  'draft',
  'legacy',
  'study',
  'plan',
};

class BackupPreview {
  const BackupPreview(this.records, {this.invalid = 0, this.duplicates = 0});
  final List<Record> records;
  final int invalid, duplicates;

  Map<String, int> get counts {
    final counts = <String, int>{};
    for (final row in records) {
      counts.update(row.kind, (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }
}

List<Record> decodeBackup(Uint8List raw, Catalog catalog) =>
    inspectBackup(raw, catalog).records;

BackupPreview inspectBackup(Uint8List raw, Catalog catalog) {
  if (raw.length > 32 * 1024 * 1024) {
    throw const FormatException('Backup exceeds 32 MB');
  }
  final data = object(jsonDecode(utf8.decode(raw, allowMalformed: false)));
  final Map<String, Record> rows = {};
  var invalid = 0, duplicate = 0;
  void accept(Record record) {
    if (rows.containsKey(record.key)) {
      duplicate++;
    } else {
      rows[record.key] = record;
    }
  }

  if (data['format'] == 'vardi-flutter') {
    final records = data['records'];
    if (data['version'] != 1 || records is! List || records.length > 50000) {
      throw const FormatException('Invalid backup schema or record count');
    }
    for (final raw in records) {
      final row = object(raw), kind = row['kind'], id = row['id'];
      if (kind is! String ||
          id is! String ||
          id.trim().isEmpty ||
          id.length > 250 ||
          row['data'] is! Map) {
        invalid++;
        continue;
      }
      try {
        final payload = checkedPayload(kind, id, object(row['data']), catalog);
        if (payload == null) {
          invalid++;
        } else {
          accept(Record(kind, id, payload));
        }
      } on TypeError {
        invalid++;
      } on FormatException {
        invalid++;
      }
    }
  } else {
    if (data['runs'] is! List || data['logs'] is! List) {
      throw const FormatException('Unknown training backup');
    }
    try {
      for (final row in migrateLegacy(data, catalog)) {
        if (row.kind == 'meta' && row.id == 'trial') {
          invalid++;
        } else {
          accept(row);
        }
      }
    } on TypeError {
      throw const FormatException('Invalid legacy backup data');
    }
  }
  if (rows.isEmpty) throw const FormatException('No supported records');
  return BackupPreview(
    rows.values.toList(),
    invalid: invalid,
    duplicates: duplicate,
  );
}

Json? checkedPayload(String kind, String id, Json payload, Catalog catalog) {
  switch (kind) {
    case 'meta' when id == 'candidate':
      if (payload['track'] is! String ||
          catalog.track(payload['track'] as String) == null)
        return null;
      return Candidate.fromJson(payload).toJson();
    case 'meta' when id == 'language':
      return const ['en', 'hi', 'mr'].contains(payload['value'])
          ? {'value': payload['value']}
          : null;
    case 'meta' when id == 'theme':
      return const ['light', 'dark', 'system'].contains(payload['value'])
          ? {'value': payload['value']}
          : null;
    case 'meta' when id == 'voice':
      return payload['value'] is bool ? {'value': payload['value']} : null;
    case 'run':
      return validRun(payload) ? portableRun(payload) : null;
    case 'route':
      final points = validRoute(payload['points']);
      return points.isEmpty ? null : {'points': points};
    case 'calendar':
      final title = payload['title'], source = payload['source'];
      if (civilDate(payload['date']) == null ||
          title is! String ||
          title.trim().isEmpty ||
          title.length > 200 ||
          (source != null && source is! String))
        return null;
      return payload;
    case sampleCompletion:
      return payload['examId'] is String && time(payload['at']) != null
          ? payload
          : null;
    case 'exam':
      final count = number(payload['total']),
          correct = number(payload['right']),
          wrong = number(payload['wrong']);
      if (time(payload['at']) == null ||
          count == null ||
          correct == null ||
          wrong == null ||
          count <= 0 ||
          count > 5000 ||
          correct < 0 ||
          wrong < 0 ||
          correct + wrong > count ||
          payload['label'] != null && payload['label'] is! String ||
          payload['language'] != null &&
              !const ['en', 'hi', 'mr'].contains(payload['language']))
        return null;
      final questions = payload['questions'];
      return questions == null ||
              questions is List &&
                  validQuestions(questions).length == questions.length
          ? payload
          : null;
    case 'bookmark':
      return Question.valid(payload) && payload['id'] == id ? payload : null;
    case 'completion':
      return time(payload['at']) != null && payload['session'] is String
          ? payload
          : null;
    case 'check':
      return payload['checked'] is bool ? payload : null;
    case 'checkin':
      final multiplier = number(payload['multiplier']);
      return time(payload['at']) != null &&
              multiplier != null &&
              multiplier >= 0 &&
              multiplier <= 1.5
          ? payload
          : null;
    case 'plan':
      final sessions = payload['sessions'];
      if (sessions is! List || sessions.isEmpty || sessions.length > 182)
        return null;
      final ids = <String>{}, dates = <DateTime>{};
      for (final row in sessions) {
        final s = Session.fromJson(object(row));
        if (!ids.add(s.id) ||
            !dates.add(s.date) ||
            s.drills.isEmpty ||
            s.drills.length > 20 ||
            s.drills.any(
              (d) =>
                  d.sets < 1 ||
                  d.sets > 100 ||
                  d.reps < 0 ||
                  d.seconds < 0 ||
                  d.rest < 0,
            ))
          return null;
      }
      return payload;
    case 'assessment':
      if (time(payload['at']) == null ||
          payload['values'] is! Map && payload['manualMarks'] is! Map) {
        return null;
      }
      if (payload['version'] != 1) return payload;
      final events = recordedEvents(payload);
      final source = payload['source'], url = payload['sourceUrl'];
      final uri = url is String ? Uri.tryParse(url) : null;
      if (payload['track'] is! String ||
          payload['post'] is! String ||
          payload['variant'] is! String ||
          payload['rules'] is! String ||
          source is! String ||
          url != null &&
              (uri == null || uri.scheme != 'https' || uri.host.isEmpty) ||
          events.isEmpty ||
          events.length > 30 ||
          events.length != objects(payload['events']).length ||
          events.map((e) => e.id).toSet().length != events.length) {
        return null;
      }
      return payload;
    case 'legacy':
    case 'study':
      return payload.isNotEmpty ? payload : null;
    default:
      return null;
  }
}

Json portableRun(Json data) => {
  for (final key in ['metres', 'seconds', 'moving', 'target', 'targetSeconds'])
    if (number(data[key]) case final value?) key: value,
  for (final key in ['at', 'mode', 'source'])
    if (data[key] case final String value) key: value,
  for (final key in ['recovered', 'legacyRouteMissing'])
    if (data[key] case final bool value) key: value,
  'splits': [
    for (final split in objects(data['splits']).take(5000))
      {
        for (final key in ['metres', 'seconds', 'elapsed'])
          if (number(split[key]) case final value?) key: value,
      },
  ],
  if (data['interval'] is Map)
    'interval': {
      for (final key in ['rounds', 'work', 'recovery'])
        if (number(object(data['interval'])[key]) case final value?)
          key: value.toInt(),
    },
};

bool validRun(Json data) {
  final m = number(data['metres']), s = number(data['seconds']);
  return m != null &&
      m >= 0 &&
      m <= 500000 &&
      s != null &&
      s > 0 &&
      s <= 86400 &&
      time(data['at']) != null;
}

List<Json> validRoute(Object? data) => [
  for (final r in objects(data).take(100000))
    if (number(r['la']) case final double la when la.abs() <= 90)
      if (number(r['lo']) case final double lo when lo.abs() <= 180)
        {
          'la': la,
          'lo': lo,
          't': number(r['t'])?.toInt(),
          'a': number(r['a']),
          'gap': r['gap'] == true,
          'weak': r['weak'] == true,
          'spd': number(r['spd']),
        },
];

List<Record> migrateLegacy(Json data, Catalog catalog, {String mode = 'file'}) {
  final result = <Record>[];
  final profile = data['profile'] is Map ? object(data['profile']) : data;
  final p = object(profile['P']);
  final track = profile['examId'];
  final originalStart = time(profile['startDate']) ?? time(profile['start']);
  if (track is String && catalog.track(track) != null && p.isNotEmpty) {
    final c = Candidate.fromJson({
      'track': track,
      'post': profile['branchId'] ?? '',
      'option': track == 'up'
          ? (p['upPost'] ?? 'constable')
          : track == 'crpf'
          ? (p['crpfTrade'] ?? '')
          : track == 'ssc_gd' && p['ladakhPET'] == true
          ? 'ladakh'
          : (profile['subId'] ?? ''),
      'sex': p['g'],
      'age': number(p['age']),
      'height': number(p['h']),
      'weight': number(p['w']),
      'marks': number(p['eduPct']),
      'education': p['eduLevel'],
      'days': number(p['days'])?.toInt(),
      'weeks': number(p['weeks'])?.toInt(),
      'diet': p['diet'],
      'equipment': p['equipment'] == true,
      'testDate': p['testDate'],
      'start': originalStart?.toIso8601String(),
      'revision': 'legacy-1',
      'zone': p['zone'],
      'category': p['category'],
      'base': p['base'],
    });
    result.add(Record('meta', 'candidate', c.toJson()));
    final trial = time(profile['trialEndDate']);
    if (mode == 'device' && trial != null)
      result.add(
        Record('meta', 'trial', {'end': dayKey(trial), 'legacy': true}),
      );
    for (final e in object(profile['done']).entries) {
      if (e.value != true || !RegExp(r'^w\d{1,2}-[0-6]$').hasMatch(e.key))
        continue;
      final week = RegExp(r'^w(\d+)-(\d)$').firstMatch(e.key)!;
      final date = originalStart?.add(
        Duration(days: (int.parse(week[1]!) - 1) * 7 + int.parse(week[2]!)),
      );
      result.add(
        Record('completion', 'legacy-1:${e.key}', {
          'at': (date ?? DateTime.utc(2000)).toIso8601String(),
          'session': 'legacy-1:${e.key}',
          'legacy': true,
        }),
      );
    }
    final rules = catalog.rules(c);
    for (final e in object(profile['docsStatus']).entries) {
      if (e.value == 'ready')
        result.add(
          Record('check', '${rules.key}:doc:${e.key}', {'checked': true}),
        );
    }
    for (final e in object(profile['med']).entries) {
      if (e.value == 'fit' || e.value == 'fix')
        result.add(
          Record('check', '${rules.key}:med:${e.key}', {
            'checked': e.value == 'fit',
            'state': e.value,
          }),
        );
    }
    for (final kind in ['applyDate', 'admitDate', 'testDate', 'docDate']) {
      final when = time(p[kind]);
      if (when != null)
        result.add(
          Record('calendar', 'legacy:$kind', {
            'date': dayKey(when),
            'title': {
              'applyDate': 'Application deadline',
              'admitDate': 'Admit card',
              'testDate': 'Recruitment test',
              'docDate': 'Document verification',
            }[kind],
            'source': 'Personal',
          }),
        );
    }
    final prep = object(profile['preparation']);
    if (['hi', 'mr', 'en'].contains(prep['language']))
      result.add(Record('meta', 'language', {'value': prep['language']}));
    if (['light', 'dark', 'system'].contains(profile['appearance']))
      result.add(Record('meta', 'theme', {'value': profile['appearance']}));
    if (prep.isNotEmpty || object(profile['mock']).isNotEmpty) {
      result.add(
        Record('legacy', 'practice', {
          'entries': object(prep['entries']),
          'mock': object(profile['mock']),
        }),
      );
      for (final e in object(prep['entries']).values.map(object)) {
        for (final a in objects(e['attempts'])) {
          final correct = number(a['correct']),
              wrong = number(a['wrong']),
              total = number(a['total']);
          if (time(a['date']) == null ||
              total == null ||
              correct == null ||
              wrong == null ||
              correct + wrong > total)
            continue;
          final id = 'legacy:${a['date']}:${a['set']}:$correct:$wrong';
          result.add(
            Record('exam', id, {
              'at': a['date'],
              'right': correct,
              'wrong': wrong,
              'total': total,
              'legacy': true,
            }),
          );
        }
      }
    }
  }
  for (final r in objects(data['runs']).take(10000)) {
    final m = number(r['km']), s = number(r['s']), at = time(r['at']);
    if (m == null ||
        m <= 0 ||
        m > 500 ||
        s == null ||
        s <= 0 ||
        s > 86400 ||
        at == null)
      continue;
    final id = 'legacy:${at.toUtc().toIso8601String()}:$m:$s';
    final points = validRoute(r['route']);
    result.add(
      Record('run', id, {
        'metres': m * 1000,
        'seconds': s,
        'at': at.toIso8601String(),
        'mode': r['mode'] ?? 'Benchmark',
        'source': r['source'] ?? (points.isEmpty ? 'manual' : 'gps'),
        'legacyRouteMissing': r['routeRef'] != null && points.isEmpty,
        'splits': [
          for (final sp in objects(r['splits']))
            if (number(sp['km']) != null && number(sp['s']) != null)
              {'metres': number(sp['km'])! * 1000, 'seconds': number(sp['s'])},
        ],
      }),
    );
    if (points.isNotEmpty) result.add(Record('route', id, {'points': points}));
  }
  for (final l in objects(data['logs']).take(20000)) {
    final values = <String, double>{};
    for (final e in object(l['v']).entries) {
      final n = number(e.value);
      if (n != null && n >= 0 && n <= 7200 && e.key.length < 40)
        values[e.key] = n;
    }
    final reported = object(l['eventMarks']);
    if (values.isEmpty && reported.isEmpty) continue;
    final versioned = '${l['entry'] ?? track ?? ''}';
    final at =
        time(l['istDate']) ??
        _legacyDate(l['d']) ??
        originalStart ??
        DateTime.utc(2000);
    final day = at.toIso8601String();
    final distance =
        number(l['distanceKm']) ??
        (versioned.startsWith('delhi/') && versioned.endsWith('/F')
            ? 0.8
            : null);
    final id =
        'legacy:$day:$versioned:${jsonEncode(values)}:${jsonEncode(reported)}';
    result.add(
      Record('assessment', id.length <= 250 ? id : id.substring(0, 250), {
        'at': day,
        'track': versioned.split('/').first,
        'values': values,
        'manualMarks': reported,
        'metres': distance == null ? null : distance * 1000,
        'legacy': true,
      }),
    );
  }
  return result;
}

DateTime? _legacyDate(Object? value) {
  if (value is! String) return null;
  final fields = value.split(RegExp(r'[/.-]'));
  if (fields.length != 3) return null;
  final day = int.tryParse(fields[0]),
      month = int.tryParse(fields[1]),
      year = int.tryParse(fields[2]);
  if (day == null ||
      month == null ||
      year == null ||
      year < 2000 ||
      day < 1 ||
      day > 31 ||
      month < 1 ||
      month > 12)
    return null;
  final date = DateTime.utc(year, month, day);
  return date.day == day ? date : null;
}

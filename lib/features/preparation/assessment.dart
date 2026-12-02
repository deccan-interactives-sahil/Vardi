import '../../core/catalog.dart';
import '../../core/repository.dart';

Json assessmentSnapshot(TrackRules rules) => {
  'version': 1,
  'track': rules.track['id'],
  'post': rules.post['id'],
  'variant': rules.key,
  'rules': rules.editionKey,
  'source': rules.source['edition'],
  'sourceUrl': rules.source['url'],
  'events': [
    for (final e in rules.events) {...e.data},
  ],
  'metres': rules.run.metres,
};

List<EventRule> recordedEvents(Json data) => [
  for (final event in objects(data['events']))
    if (event['id'] is String &&
        event['title'] is String &&
        event['type'] is String &&
        event['unit'] is String &&
        (event['manualMax'] == null || event['manualMax'] is int))
      EventRule(event),
];

bool sameEvent(EventRule a, EventRule b) =>
    a.id == b.id &&
    a.type == b.type &&
    a.unit == b.unit &&
    a.metres == b.metres &&
    number(a.data['weight']) == number(b.data['weight']) &&
    (a.type != 'throw' || number(a.data['weight']) != null);

List<(DateTime, double)> eventHistory(
  Iterable<Record> rows,
  TrackRules rules,
  EventRule event, {
  String? method,
}) {
  final found = <(DateTime, double)>[];
  if (event.type == 'check') return found;
  for (final row in rows) {
    final data = row.data;
    if (data['version'] != 1 ||
        data['rules'] != rules.editionKey ||
        data['variant'] != rules.key)
      continue;
    final saved = recordedEvents(
      data,
    ).where((e) => e.id == event.id).firstOrNull;
    final at = time(data['at']),
        value = number(object(data['values'])[event.id]);
    if (saved == null ||
        !sameEvent(saved, event) ||
        value == null ||
        !event.valid(value) ||
        at == null ||
        method != null && object(data['methods'])[event.id] != method)
      continue;
    found.add((at, value));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return found;
}

List<EventRule> comparableEvents(Iterable<Record> rows, TrackRules rules) {
  final events = <EventRule>[];
  final samples = rows
      .where((r) => r.data['rules'] == rules.editionKey)
      .toList();
  for (final e in rules.events.where((e) => e.type != 'check')) {
    if (e.type == 'throw' && number(e.data['weight']) == null) {
      final weights = <double>{
        for (final row in samples)
          for (final saved in recordedEvents(row.data))
            if (saved.id == e.id)
              if (number(saved.data['weight']) case final weight?) weight,
      };
      for (final weight in weights) {
        events.add(EventRule({...e.data, 'weight': weight}));
      }
    } else {
      events.add(e);
    }
  }
  return events;
}

double? eventBest(Iterable<(DateTime, double)> results, EventRule event) {
  double? best;
  for (final (_, value) in results) {
    if (best == null || (event.timed ? value < best : value > best))
      best = value;
  }
  return best;
}

double? assessmentValue(EventRule event, String input, {String? minutes}) {
  final seconds = double.tryParse(input.trim().replaceAll(',', '.'));
  if (event.type != 'run')
    return seconds != null && event.valid(seconds) ? seconds : null;
  final m = (minutes ?? '').trim();
  final min = m.isEmpty ? 0 : int.tryParse(m);
  if (min == null || min < 0 || seconds == null || seconds < 0 || seconds >= 60)
    return null;
  final total = min * 60 + seconds;
  return event.valid(total) ? total : null;
}

Json calculatedAssessment({
  required Json snapshot,
  required DateTime at,
  required Map<String, double> values,
  required Map<String, int> manualMarks,
  required Map<String, String> methods,
  required String note,
}) {
  final events = recordedEvents(snapshot);
  final measured = {
    for (final event in events)
      if (values[event.id] case final value? when event.valid(value))
        event.id: value,
  };
  final entered = {
    for (final event in events)
      if (manualMarks[event.id] case final marks?
          when event.validManualMarks(marks))
        event.id: marks,
  };
  return {
    ...snapshot,
    'at': at.toIso8601String(),
    'note': note,
    'values': measured,
    'manualMarks': entered,
    'methods': {
      for (final id in measured.keys) id: methods[id] ?? 'Manual measurement',
    },
    'officialTableMarks': {
      for (final event in events)
        if (event.score(measured[event.id]) case final score?) event.id: score,
    },
    'thresholds': {
      for (final event in events)
        if (event.passed(measured[event.id]) case final passes?)
          event.id: passes,
    },
    'partial': measured.length != events.length,
  };
}

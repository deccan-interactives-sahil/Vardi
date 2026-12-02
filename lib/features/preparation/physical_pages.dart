import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../app/model.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/repository.dart';
import '../../core/ui.dart';
import '../running/run_pages.dart';
import '../running/track.dart';
import 'assessment.dart';

class PhysicalPage extends StatelessWidget {
  const PhysicalPage({super.key});

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), rules = app.rules;
    final history = app
        .records('assessment')
        .where((r) => r.data['track'] == rules.track['id']);
    final key = 'physical/${rules.editionKey}';
    final resume = app.data('draft', key).isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Physical Test Lab'))),
      body: PageBody(
        children: [
          PageTitle('Physical Test Lab', rules.post['title'] as String),
          Text(rules.source['edition'] as String),
          space(12),
          TileAction(
            Icons.edit_note_outlined,
            'Quick assessment',
            'Record a measured event or marks from your score sheet',
            () => openPage(
              c,
              AssessmentEntry(snapshot: assessmentSnapshot(rules)),
            ),
          ),
          TileAction(
            Icons.play_circle_outline,
            resume ? 'Resume test simulation' : 'Full test simulation',
            'Work through your events in a guided practice session',
            () => openPage(
              c,
              AssessmentEntry(
                snapshot: assessmentSnapshot(rules),
                draftKey: key,
              ),
            ),
          ),
          space(12),
          const LineTitle('Assessment history'),
          if (history.isEmpty)
            Text(tr(c, 'Your saved event results will appear here.')),
          for (final row in history.take(30))
            TileAction(
              Icons.history_rounded,
              time(row.data['at']) == null
                  ? 'Assessment summary'
                  : shortDate(c, time(row.data['at'])!),
              row.data['version'] != 1
                  ? 'Legacy assessment'
                  : row.data['partial'] == true
                  ? 'Partial assessment'
                  : (row.data['source'] as String? ?? 'Assessment summary'),
              () => openPage(c, AssessmentSummary(record: row)),
            ),
        ],
      ),
    );
  }
}

class AssessmentEntry extends StatefulWidget {
  const AssessmentEntry({
    super.key,
    required this.snapshot,
    this.record,
    this.draftKey,
  });
  final Json snapshot;
  final Record? record;
  final String? draftKey;

  @override
  State<AssessmentEntry> createState() => _AssessmentEntryState();
}

class _AssessmentEntryState extends State<AssessmentEntry> {
  final form = GlobalKey<FormState>();
  final values = <String, double>{};
  final marks = <String, int>{};
  final methods = <String, String>{};
  final weights = <String, double>{};
  final minutes = <String, TextEditingController>{};
  final inputs = <String, TextEditingController>{};
  final note = TextEditingController();
  final sprintWatch = Stopwatch();
  Timer? ticker;
  late final AppModel app;
  late final List<EventRule> events;
  late final Json snapshot;
  late final String id;
  late final DateTime at;
  int stage = -1;
  bool saving = false, recorded = false, draftError = false;
  Future<void> pending = Future.value();
  bool get guided => widget.draftKey != null;

  @override
  void initState() {
    super.initState();
    app = VardiScope.read(context);
    final draft = guided
        ? app.data('draft', widget.draftKey!)
        : <String, dynamic>{};
    final data = widget.record?.data ?? draft;
    snapshot = data['version'] == 1 ? data : widget.snapshot;
    events = recordedEvents(snapshot);
    at = time(data['at']) ?? app.clock();
    final base = at.microsecondsSinceEpoch.toString();
    var key = widget.record?.id ?? data['id'] as String? ?? base;
    for (
      var suffix = 1;
      widget.record == null &&
          data['id'] == null &&
          app.data('assessment', key).isNotEmpty;
      suffix++
    ) {
      key = '$base-$suffix';
    }
    id = key;
    stage = (number(draft['stage'])?.toInt() ?? -1).clamp(-1, events.length);
    note.text = data['note'] as String? ?? '';
    for (final event in events) {
      final value = number(object(data['values'])[event.id]);
      final mark = object(data['manualMarks'])[event.id];
      final method = object(data['methods'])[event.id];
      if (number(event.data['weight']) case final kg?) weights[event.id] = kg;
      if (value != null && event.valid(value)) values[event.id] = value;
      if (mark is int && event.validManualMarks(mark)) marks[event.id] = mark;
      if (method is String) methods[event.id] = method;
      if (event.type == 'run') {
        minutes[event.id] = TextEditingController(
          text: value == null ? '' : '${value ~/ 60}',
        );
      }
      inputs[event.id] = TextEditingController(
        text: value == null
            ? ''
            : displayNumber(event.type == 'run' ? value % 60 : value),
      );
    }
    if (guided && draft.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) saveDraft();
      });
    }
  }

  @override
  void dispose() {
    ticker?.cancel();
    note.dispose();
    for (final field in [...minutes.values, ...inputs.values]) {
      field.dispose();
    }
    super.dispose();
  }

  Json result() => calculatedAssessment(
    snapshot: {
      ...snapshot,
      'events': [
        for (final event in events)
          {
            ...event.data,
            if (event.type == 'throw') 'weight': weights[event.id],
          },
      ],
    },
    at: at,
    values: values,
    manualMarks: marks,
    methods: methods,
    note: note.text.trim(),
  );

  void saveDraft() {
    final key = widget.draftKey;
    if (key == null || saving || recorded) return;
    final snap = {...result(), 'id': id, 'stage': stage};
    pending = pending.then((_) async {
      try {
        await app.store('draft', key, snap);
        if (mounted && draftError) setState(() => draftError = false);
      } catch (_) {
        if (mounted) setState(() => draftError = true);
      }
    });
  }

  Future<void> save() async {
    if (saving || recorded || form.currentState?.validate() == false) return;
    final data = result()
      ..remove('stage')
      ..remove('id');
    if (object(data['values']).isEmpty && object(data['manualMarks']).isEmpty) {
      message(context, 'Enter a result before saving');
      return;
    }
    setState(() => saving = true);
    try {
      await pending;
      final row = Record('assessment', id, data);
      await app.change(
        write: [row],
        delete: [if (widget.draftKey case final key?) ('draft', key)],
      );
      recorded = true;
      if (mounted)
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => AssessmentSummary(record: row),
          ),
        );
    } catch (_) {
      if (mounted) message(context, 'Results could not be saved');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void next() {
    if (form.currentState?.validate() == false) return;
    sprintWatch
      ..stop()
      ..reset();
    ticker?.cancel();
    setState(() => stage++);
    saveDraft();
  }

  void changed(EventRule event) {
    final value = assessmentValue(
      event,
      inputs[event.id]!.text,
      minutes: minutes[event.id]?.text,
    );
    setState(() {
      if (value == null) {
        values.remove(event.id);
      } else {
        values[event.id] = value;
      }
      if (methods[event.id] != 'Official score sheet')
        methods[event.id] = 'Manual measurement';
    });
    saveDraft();
  }

  void recordTime(EventRule event) {
    if (sprintWatch.isRunning) {
      sprintWatch.stop();
      ticker?.cancel();
      final value = sprintWatch.elapsedMilliseconds / 1000;
      if (!event.valid(value)) {
        setState(() {});
        message(context, 'Enter a valid measurement');
        return;
      }
      setState(() {
        inputs[event.id]!.text = value.toStringAsFixed(2);
        values[event.id] = double.parse(inputs[event.id]!.text);
        methods[event.id] = 'Stopwatch timing';
      });
      saveDraft();
      return;
    }
    sprintWatch
      ..reset()
      ..start();
    setState(() {});
    ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> benchmark(EventRule event) async {
    if (app.data('draft', 'run').isNotEmpty) {
      message(context, 'Finish or discard the existing GPS run first.');
      return;
    }
    final metres = event.metres!;
    final run = await openPage<Json>(context, RunPage(benchmarkMetres: metres));
    if (!mounted || run == null) return;
    final distance = number(run['metres']), seconds = number(run['seconds']);
    if (distance == null ||
        seconds == null ||
        (distance - metres).abs() > math.max(10, metres * .02) ||
        !event.valid(seconds)) {
      message(
        context,
        'Saved to Run history. The measured distance did not match this event.',
      );
      return;
    }
    setState(() {
      final rounded = double.parse(seconds.toStringAsFixed(1));
      minutes[event.id]!.text = '${rounded ~/ 60}';
      inputs[event.id]!.text = displayNumber(rounded % 60);
      values[event.id] = rounded;
      methods[event.id] = 'GPS benchmark';
    });
    saveDraft();
  }

  @override
  Widget build(BuildContext c) {
    final review = guided && stage == events.length;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            tr(c, guided ? 'Full test simulation' : 'Quick assessment'),
          ),
        ),
        body: Form(
          key: form,
          child: PageBody(
            children: [
              if (draftError)
                Text(tr(c, 'Assessment draft could not be saved.')),
              Text(
                snapshot['source'] as String? ?? '',
                style: c.type.labelMedium,
              ),
              if (snapshot['sourceUrl'] case final String url)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text(tr(c, 'Open official notification')),
                    onPressed: () async {
                      try {
                        await app.device.browse(url);
                      } catch (_) {
                        if (c.mounted) message(c, 'Could not open this link');
                      }
                    },
                  ),
                ),
              if (guided && stage < 0) ...[
                const PageTitle(
                  'Prepare and warm up',
                  'This sequence is a practice format. Follow your recruitment unit’s instructions on test day.',
                ),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          c,
                          'Use a measured course or track. Bring a stopwatch and use supervised equipment for throws.',
                        ),
                      ),
                      space(8),
                      Text(
                        tr(
                          c,
                          'Warm up gradually. Rest between events until ready, and stop if you feel pain or dizziness.',
                        ),
                      ),
                      space(8),
                      for (final event in events) Text(tr(c, event.title)),
                    ],
                  ),
                ),
                space(16),
                FilledButton(
                  onPressed: next,
                  child: Text(tr(c, 'Begin practice events')),
                ),
              ] else if (guided && !review) ...[
                Text(
                  tr(c, 'Event {current} of {total}', {
                    'current': stage + 1,
                    'total': events.length,
                  }),
                ),
                space(8),
                eventCard(c, events[stage]),
                space(12),
                FilledButton(
                  onPressed: sprintWatch.isRunning ? null : next,
                  child: Text(
                    tr(
                      c,
                      stage + 1 == events.length
                          ? 'Review assessment'
                          : 'Next event',
                    ),
                  ),
                ),
              ] else ...[
                if (review) ...[
                  const LineTitle('Review assessment'),
                  AssessmentResults(data: result()),
                ] else ...[
                  for (final e in events) ...[eventCard(c, e), space(10)],
                ],
                space(10),
                TextField(
                  controller: note,
                  maxLength: 300,
                  onChanged: (_) => saveDraft(),
                  decoration: InputDecoration(
                    labelText: tr(c, 'Notes (optional)'),
                  ),
                ),
                if (review)
                  TextButton(
                    onPressed: () {
                      setState(() => stage = 0);
                      saveDraft();
                    },
                    child: Text(tr(c, 'Edit event measurements')),
                  ),
                FilledButton(
                  onPressed: saving || recorded ? null : save,
                  child: Text(tr(c, 'Save practice results')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget eventCard(BuildContext c, EventRule e) {
    final run = e.type == 'run', raw = inputs[e.id]!;
    final compatible = snapshot['rules'] == app.rules.editionKey;
    final best = !compatible
        ? null
        : eventBest(
            eventHistory(
              app.records('assessment'),
              app.rules,
              EventRule({
                ...e.data,
                if (e.type == 'throw') 'weight': weights[e.id],
              }),
              method: methods[e.id] ?? 'Manual measurement',
            ),
            e,
          );
    Widget field(
      String label,
      TextEditingController controller,
      String key, {
      bool decimal = true,
    }) => TextFormField(
      key: ValueKey(key),
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      decoration: InputDecoration(labelText: tr(c, label)),
      onChanged: (_) => changed(e),
      validator: (_) {
        if (raw.text.trim().isEmpty &&
            (minutes[e.id]?.text.trim().isEmpty ?? true))
          return null;
        return assessmentValue(e, raw.text, minutes: minutes[e.id]?.text) ==
                null
            ? tr(c, 'Enter a valid measurement')
            : null;
      },
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr(c, e.title), style: c.type.titleMedium),
          Text(eventInfo(c, e), style: c.type.bodySmall),
          if (e.type == 'sprint')
            Text(
              tr(
                c,
                'Use a measured sprint lane and a stopwatch. GPS is unavailable for sprint timing.',
              ),
            ),
          if (e.type == 'throw')
            Text(
              tr(
                c,
                'Enter a measured distance from a supervised throw. Confirm the implement with your unit.',
              ),
            ),
          if (guided && stage > 0)
            Text(
              tr(c, 'Recover before the next effort.'),
              style: c.type.bodySmall,
            ),
          space(8),
          if (e.type == 'check')
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: values[e.id] == 1,
              title: Text(tr(c, 'Reviewed with an instructor')),
              onChanged: (flag) {
                setState(() {
                  if (flag == true) {
                    values[e.id] = 1;
                  } else {
                    values.remove(e.id);
                  }
                });
                saveDraft();
              },
            )
          else if (run)
            Row(
              children: [
                Expanded(
                  child: field(
                    'Minutes',
                    minutes[e.id]!,
                    'physical.${e.id}.minutes',
                    decimal: false,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: field('Seconds', raw, 'physical.${e.id}')),
              ],
            )
          else if (e.type == 'reps')
            Row(
              children: [
                IconButton(
                  tooltip: tr(c, 'Decrease repetitions'),
                  onPressed: (values[e.id] ?? 0) <= 0
                      ? null
                      : () {
                          raw.text = ((values[e.id] ?? 0).toInt() - 1)
                              .toString();
                          changed(e);
                        },
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: field(
                    'Repetitions',
                    raw,
                    'physical.${e.id}',
                    decimal: false,
                  ),
                ),
                IconButton(
                  tooltip: tr(c, 'Increase repetitions'),
                  onPressed: (values[e.id] ?? 0) >= 300
                      ? null
                      : () {
                          raw.text = ((values[e.id] ?? 0).toInt() + 1)
                              .toString();
                          changed(e);
                        },
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            )
          else
            TextFormField(
              key: ValueKey('physical.${e.id}'),
              controller: raw,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: tr(c, 'Measured result ({unit})', {'unit': e.unit}),
              ),
              onChanged: (_) => changed(e),
              validator: (text) =>
                  text == null ||
                      text.trim().isEmpty ||
                      assessmentValue(e, text) != null
                  ? null
                  : tr(c, 'Enter a valid measurement'),
            ),
          if (run && guided && (e.metres ?? 0) >= 400)
            TextButton.icon(
              onPressed: () => benchmark(e),
              icon: const Icon(Icons.sensors),
              label: Text(tr(c, 'Record GPS benchmark')),
            ),
          if (e.type == 'sprint' && guided)
            OutlinedButton(
              onPressed: () => recordTime(e),
              child: Text(
                sprintWatch.isRunning
                    ? '${tr(c, 'Stop stopwatch')} · ${(sprintWatch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s'
                    : tr(c, 'Start stopwatch'),
              ),
            ),
          if (values.containsKey(e.id) && e.type != 'check') ...[
            space(8),
            DropdownButtonFormField<String>(
              key: ValueKey('method:${e.id}:${methods[e.id]}'),
              initialValue:
                  const [
                    'Manual measurement',
                    'Official score sheet',
                    'GPS benchmark',
                    'Stopwatch timing',
                  ].contains(methods[e.id])
                  ? methods[e.id]
                  : 'Manual measurement',
              decoration: InputDecoration(
                labelText: tr(c, 'Measurement method'),
              ),
              isExpanded: true,
              items: [
                for (final method in {
                  'Manual measurement',
                  'Official score sheet',
                  if (methods[e.id] == 'GPS benchmark') 'GPS benchmark',
                  if (methods[e.id] == 'Stopwatch timing') 'Stopwatch timing',
                })
                  DropdownMenuItem(
                    value: method,
                    child: Text(tr(c, method), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (method) {
                if (method != null) {
                  setState(() => methods[e.id] = method);
                  saveDraft();
                }
              },
            ),
          ],
          if (e.type == 'throw') ...[
            space(8),
            TextFormField(
              key: ValueKey('equipment:${e.id}'),
              initialValue: weights[e.id] == null
                  ? null
                  : displayNumber(weights[e.id]!),
              decoration: InputDecoration(
                labelText: tr(c, 'Actual implement weight (kg, optional)'),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (raw) {
                if (raw == null || raw.trim().isEmpty) return null;
                final n = double.tryParse(raw.replaceAll(',', '.'));
                return n != null && n.isFinite && n > 0 && n <= 20
                    ? null
                    : tr(c, 'Enter a valid measurement');
              },
              onChanged: (raw) {
                final n = double.tryParse(raw.replaceAll(',', '.'));
                setState(() {
                  if (n != null && n.isFinite && n > 0 && n <= 20) {
                    weights[e.id] = n;
                  } else {
                    weights.remove(e.id);
                  }
                });
                saveDraft();
              },
            ),
          ],
          if (e.manualMax != null) ...[
            space(8),
            TextFormField(
              key: ValueKey('physical.marks.${e.id}'),
              initialValue: marks[e.id]?.toString(),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr(c, 'Marks from notice (optional)'),
              ),
              validator: (text) =>
                  text == null ||
                      text.trim().isEmpty ||
                      e.validManualMarks(int.tryParse(text))
                  ? null
                  : tr(c, 'Enter marks within the range'),
              onChanged: (text) {
                final mark = int.tryParse(text);
                setState(() {
                  if (e.validManualMarks(mark)) {
                    marks[e.id] = mark!;
                  } else {
                    marks.remove(e.id);
                  }
                });
                saveDraft();
              },
            ),
          ],
          if (best != null)
            Text(
              tr(c, 'Best recorded: {value} {unit}', {
                'value': displayNumber(best),
                'unit': e.unit,
              }),
            ),
        ],
      ),
    );
  }
}

String displayNumber(num value) =>
    value.toStringAsFixed(value % 1 == 0 ? 0 : 2);

class AssessmentSummary extends StatelessWidget {
  const AssessmentSummary({super.key, required this.record});
  final Record record;

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), modern = record.data['version'] == 1;
    final stored = app.data('assessment', record.id);
    final data = stored.isEmpty ? record.data : stored;
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Assessment summary'))),
      body: PageBody(
        children: [
          AssessmentResults(data: data),
          space(14),
          if (modern)
            OutlinedButton(
              onPressed: () => openPage(
                c,
                AssessmentEntry(
                  snapshot: data,
                  record: Record('assessment', record.id, data),
                ),
              ),
              child: Text(tr(c, 'Edit result')),
            ),
          FilledButton(
            onPressed: () => Navigator.of(c).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AssessmentEntry(snapshot: assessmentSnapshot(app.rules)),
              ),
            ),
            child: Text(tr(c, 'New assessment')),
          ),
        ],
      ),
    );
  }
}

class AssessmentResults extends StatelessWidget {
  const AssessmentResults({super.key, required this.data});
  final Json data;
  @override
  Widget build(BuildContext c) {
    final values = object(data['values']),
        manual = object(data['manualMarks']),
        auto = object(data['officialTableMarks']),
        methods = object(data['methods']),
        thresholds = object(data['thresholds']);
    final events = recordedEvents(data);
    final max = events.fold<int>(0, (sum, e) => sum + (e.manualMax ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LineTitle(
          data['version'] != 1
              ? 'Legacy assessment'
              : data['partial'] == true
              ? 'Partial assessment'
              : 'Assessment complete',
        ),
        if (time(data['at']) case final date?) Text(shortDate(c, date)),
        if (data['source'] is String) Text(data['source'] as String),
        if (events.isEmpty)
          for (final entry in {...values, ...manual, ...auto}.entries)
            ListTile(
              title: Text(entry.key),
              trailing: Text('${values[entry.key] ?? entry.value}'),
            ),
        for (final e in events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr(c, e.title)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (methods[e.id] case final String method) Text(tr(c, method)),
                if (number(e.data['weight']) case final weight?)
                  Text(
                    tr(c, 'Implement weight {weight} kg', {
                      'weight': displayNumber(weight),
                    }),
                  ),
                if (manual[e.id] case final int marks)
                  Text(tr(c, '{score} manual marks', {'score': marks})),
                if (auto[e.id] case final int marks)
                  Text(
                    tr(c, '{score} official-table practice marks', {
                      'score': marks,
                    }),
                  ),
                if (thresholds[e.id] case final bool pass)
                  Text(
                    tr(
                      c,
                      pass
                          ? 'Practice threshold met'
                          : 'Below practice threshold',
                    ),
                  ),
                Text(
                  number(values[e.id]) == null
                      ? tr(c, 'Unmeasured')
                      : e.type == 'check'
                      ? tr(c, 'Reviewed with an instructor')
                      : e.type == 'run'
                      ? elapsedText(number(values[e.id])!)
                      : '${displayNumber(number(values[e.id])!)} ${e.unit}',
                  style: c.type.titleMedium,
                ),
              ],
            ),
          ),
        if (manual.isNotEmpty && max > 0)
          Text(
            tr(c, 'Entered marks {marks}/{max} · {count}/{total} events', {
              'marks': manual.values.fold<int>(
                0,
                (sum, m) => sum + (m is int ? m : 0),
              ),
              'max': max,
              'count': manual.length,
              'total': events.where((e) => e.manualMax != null).length,
            }),
          ),
        if (data['note'] case final String note when note.isNotEmpty)
          Text(note),
      ],
    );
  }
}

String eventInfo(BuildContext c, EventRule e) {
  final cutoff = e.cutoff;
  if (cutoff != null)
    return tr(
      c,
      e.timed ? 'Finish within {threshold} {unit}' : 'Reach {threshold} {unit}',
      {
        'threshold': cutoff.toStringAsFixed(cutoff % 1 == 0 ? 0 : 2),
        'unit': e.unit,
      },
    );
  if (e.manualMax != null)
    return tr(c, 'Enter official marks from your notice (maximum {max})', {
      'max': e.manualMax!,
    });
  return tr(
    c,
    e.type == 'check' ? 'Review with an instructor' : 'Practice reference only',
  );
}

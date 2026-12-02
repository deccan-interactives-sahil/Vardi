import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/catalog.dart';
import '../core/repository.dart';
import '../core/ui.dart';
import '../features/preparation/prep_pages.dart';
import '../features/preparation/assessment.dart';
import '../features/running/run_pages.dart';
import 'scope.dart';

class ProgressPage extends StatefulWidget {
  const ProgressPage({super.key});
  @override
  State<ProgressPage> createState() => _ProgressState();
}

class _ProgressState extends State<ProgressPage> {
  int days = 7;
  DateTimeRange? range;
  int? selected;
  String series = 'Distance';
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), today = app.today;
    final start = range?.start ?? today.subtract(Duration(days: days - 1)),
        end = range?.end ?? today;
    bool included(Record r) {
      final date = time(r.data['at']);
      if (date == null) return false;
      final day = indiaDay(date);
      return !day.isBefore(start) && !day.isAfter(end);
    }

    final runs = app.records('run').where(included).toList().reversed.toList();
    final workouts = app.records('completion').where(included).toList();
    final exams = app.records('exam').where(included).toList();
    final total = runs.fold<double>(
      0,
      (n, r) => n + (number(r.data['metres']) ?? 0),
    );
    final correct = exams.fold<double>(
      0,
      (n, r) => n + (number(r.data['right']) ?? 0),
    );
    final wrong = exams.fold<double>(
      0,
      (n, r) => n + (number(r.data['wrong']) ?? 0),
    );
    final assessments = app.records('assessment').where(included).toList();
    final compatible = comparableEvents(assessments, app.rules);
    final written = [
      for (final exam in exams.reversed)
        if (time(exam.data['at']) case final date?)
          if ((number(exam.data['right']) ?? 0) +
                  (number(exam.data['wrong']) ?? 0) >
              0)
            (
              date,
              100 *
                  (number(exam.data['right']) ?? 0) /
                  ((number(exam.data['right']) ?? 0) +
                      (number(exam.data['wrong']) ?? 0)),
            ),
    ];
    final samples = runs.take(180).toList();
    final values = [
      for (final r in samples)
        series == 'Distance'
            ? (number(r.data['metres']) ?? 0) / 1000
            : (number(r.data['seconds']) ?? 0) *
                  1000 /
                  math.max(1, number(r.data['metres']) ?? 0) /
                  60,
    ];
    final active = selected != null && selected! < samples.length
        ? samples[selected!]
        : null;
    return PageBody(
      children: [
        const PageTitle(
          'Progress',
          'See how your actual training and written practice are changing.',
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final n in [7, 30, 90])
              ChoiceChip(
                label: Text(tr(c, '{days} days', {'days': n})),
                selected: range == null && days == n,
                onSelected: (_) => setState(() {
                  days = n;
                  range = null;
                  selected = null;
                }),
              ),
            ActionChip(
              label: Text(tr(c, 'Custom')),
              onPressed: () async {
                final chosen = await showDateRangePicker(
                  context: c,
                  firstDate: DateTime(2020),
                  lastDate: today,
                  initialDateRange:
                      range ?? DateTimeRange(start: start, end: end),
                );
                if (chosen != null && mounted)
                  setState(() {
                    range = DateTimeRange(
                      start: indiaDay(chosen.start),
                      end: indiaDay(chosen.end),
                    );
                    selected = null;
                  });
              },
            ),
          ],
        ),
        space(12),
        Panel(
          child: Wrap(
            spacing: 24,
            runSpacing: 13,
            children: [
              Metric(
                '${(total / 1000).toStringAsFixed(1)} km',
                'Total distance',
              ),
              Metric('${workouts.length}', 'Workouts'),
              Metric(
                correct + wrong == 0
                    ? '—'
                    : '${(100 * correct / (correct + wrong)).round()}%',
                'Practice accuracy',
              ),
            ],
          ),
        ),
        space(16),
        const LineTitle('Running trend'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final value in ['Distance', 'Pace / km'])
                    ChoiceChip(
                      label: Text(tr(c, value)),
                      selected: series == value,
                      onSelected: (_) => setState(() {
                        series = value;
                        selected = null;
                      }),
                    ),
                ],
              ),
              if (runs.isEmpty)
                Text(tr(c, 'Record a run to see your distance and pace here.'))
              else ...[
                Text(
                  tr(
                    c,
                    series == 'Distance'
                        ? 'Kilometres'
                        : 'Minutes per kilometre',
                  ),
                  style: c.type.labelSmall,
                ),
                const SizedBox(height: 5),
                Semantics(
                  label: tr(c, 'Running trend'),
                  child: LayoutBuilder(
                    builder: (c, constraints) => GestureDetector(
                      onTapDown: (event) => setState(
                        () => selected =
                            (((event.localPosition.dx - 27) /
                                        math.max(
                                          1,
                                          constraints.maxWidth - 41,
                                        )) *
                                    math.max(0, values.length - 1))
                                .round()
                                .clamp(0, values.length - 1),
                      ),
                      child: SizedBox(
                        height: 138,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _Trend(
                            values,
                            c.colors.secondary,
                            c.colors.outlineVariant,
                            c.colors.onSurfaceVariant,
                            selected,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      shortDate(c, time(samples.first.data['at'])!),
                      style: c.type.labelSmall,
                    ),
                    Text(
                      shortDate(c, time(samples.last.data['at'])!),
                      style: c.type.labelSmall,
                    ),
                  ],
                ),
                if (active != null)
                  TextButton(
                    onPressed: () => openPage(c, RunDetail(id: active.id)),
                    child: Text(
                      '${shortDate(c, time(active.data['at'])!)} · ${values[selected!].toStringAsFixed(2)}',
                    ),
                  ),
              ],
            ],
          ),
        ),
        space(12),
        TileAction(
          Icons.route_outlined,
          'Run history',
          'Inspect distances, splits, and saved routes',
          () => openPage(c, const RunHistory()),
        ),
        TileAction(
          Icons.rule_outlined,
          'Physical test results',
          'Log practice results for your entry',
          () => openPage(c, const PhysicalPage()),
        ),
        TileAction(
          Icons.assignment_outlined,
          'Practice history',
          'Review results and subject accuracy',
          () => openPage(c, const PracticePicker()),
        ),
        space(12),
        const LineTitle('Physical event trends'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in compatible)
                if (e.timed || ['throw', 'jump', 'reps'].contains(e.type))
                  for (final method in const [
                    'Manual measurement',
                    'Official score sheet',
                    'GPS benchmark',
                    'Stopwatch timing',
                  ])
                    if (eventHistory(assessments, app.rules, e, method: method)
                        case final rows when rows.isNotEmpty)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(tr(c, e.title)),
                        subtitle: Text(
                          [
                            tr(c, method),
                            if (number(e.data['weight']) case final kg?)
                              '${displayNumber(kg)} kg',
                            tr(c, 'Best recorded: {value} {unit}', {
                              'value': displayNumber(eventBest(rows, e)!),
                              'unit': e.unit,
                            }),
                          ].join(' · '),
                        ),
                        children: [
                          if (rows.length >= 2) trendChart(c, rows, e.unit),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              tr(
                                c,
                                e.type == 'sprint'
                                    ? 'Use the same sprint distance and timing method.'
                                    : e.type == 'throw'
                                    ? 'Use the same implement weight and recording method.'
                                    : 'Compare runs over the same measured distance.',
                              ),
                            ),
                          ),
                        ],
                      ),
              if (!compatible.any(
                (e) => eventHistory(assessments, app.rules, e).isNotEmpty,
              ))
                Text(
                  tr(
                    c,
                    'Add comparable event measurements to see your progress.',
                  ),
                ),
              if (app.rules.events.any((e) => e.type == 'throw') &&
                  !compatible.any((e) => e.type == 'throw'))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    tr(
                      c,
                      'Record the actual implement weight to compare throws.',
                    ),
                  ),
                ),
            ],
          ),
        ),
        space(16),
        const LineTitle('Recent assessments'),
        for (final row in assessments.take(3))
          TileAction(
            Icons.rule_outlined,
            shortDate(c, time(row.data['at'])!),
            row.data['version'] != 1
                ? 'Legacy assessment'
                : row.data['partial'] == true
                ? 'Partial assessment'
                : 'Assessment complete',
            () => openPage(c, AssessmentSummary(record: row)),
          ),
        if (assessments.isEmpty)
          Text(tr(c, 'Your saved event results will appear here.')),
        space(16),
        const LineTitle('Written practice trend'),
        Panel(
          child: written.length < 2
              ? Text(tr(c, 'Complete two practice sets to compare accuracy.'))
              : trendChart(c, written, '%'),
        ),
        space(12),
        Metric(
          '${app.thisWeek.where(app.done).length}/${app.thisWeek.length}',
          'Weekly consistency',
        ),
        space(16),
        const LineTitle('Milestones'),
        if (app.records('run').isEmpty && app.records('completion').length < 3)
          Panel(
            child: Text(
              tr(
                c,
                'Log your first run or complete three workouts to record a milestone.',
              ),
            ),
          ),
        if (app.records('run').isNotEmpty)
          ListTile(
            leading: const Icon(Icons.check_circle_outline),
            title: Text(tr(c, 'First run recorded')),
          ),
        if (app.records('completion').length >= 3)
          ListTile(
            leading: const Icon(Icons.check_circle_outline),
            title: Text(tr(c, 'Three workouts completed')),
          ),
      ],
    );
  }

  Widget trendChart(
    BuildContext c,
    List<(DateTime, double)> rows,
    String unit,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(unit, style: c.type.labelSmall),
      SizedBox(
        height: 116,
        child: CustomPaint(
          painter: _Trend(
            rows.map((r) => r.$2).toList(),
            c.colors.secondary,
            c.colors.outlineVariant,
            c.colors.onSurfaceVariant,
            null,
          ),
        ),
      ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(shortDate(c, rows.first.$1), style: c.type.labelSmall),
          Text(shortDate(c, rows.last.$1), style: c.type.labelSmall),
        ],
      ),
    ],
  );
}

class _Trend extends CustomPainter {
  _Trend(this.values, this.line, this.grid, this.ink, this.selected);
  final List<double> values;
  final Color line, grid, ink;
  final int? selected;
  @override
  void paint(Canvas canvas, Size size) {
    const left = 27.0;
    final maximum = math.max(1.0, values.reduce(math.max) * 1.10);
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = 10 + (size.height - 20) * i / 3;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: (maximum * (3 - i) / 3).toStringAsFixed(1),
          style: TextStyle(fontSize: 9, color: ink),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - 5));
    }
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          left + (size.width - left - 10) * i / math.max(1, values.length - 1),
          10 + (size.height - 20) * (1 - values[i] / maximum),
        ),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = line,
    );
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(
        points[i],
        i == selected ? 5 : 2.6,
        Paint()..color = line,
      );
    }
  }

  @override
  bool shouldRepaint(_Trend old) =>
      old.values != values || old.selected != selected || old.line != line;
}

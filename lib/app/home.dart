import 'package:flutter/material.dart';
import '../core/catalog.dart';
import '../core/ui.dart';
import '../features/running/run_pages.dart';
import '../features/running/track.dart';
import '../features/preparation/assessment.dart';
import '../features/training/training.dart';
import '../features/training/workout_page.dart';
import '../features/preparation/prep_pages.dart';
import 'scope.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.showTraining});
  final VoidCallback showTraining;
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c),
        p = app.candidate!,
        scheduled = app.todaySession;
    final s = scheduled ?? app.nextSession;
    final complete = scheduled != null && app.done(scheduled);
    final assessments = app.records('assessment');
    final best = eventBest(
      eventHistory(assessments, app.rules, app.rules.run),
      app.rules.run,
    );
    bool todayRecord(String kind) => app.records(kind).any((r) {
      final date = time(r.data['at']);
      return date != null &&
          indiaDay(date) == app.today &&
          (r.data['track'] == null || r.data['track'] == p.track);
    });
    final objectives = [
      (
        Icons.edit_note_outlined,
        'Written practice',
        'Daily preparation',
        todayRecord('exam'),
        () => openPage(c, const PracticePicker()),
      ),
      (
        Icons.fact_check_outlined,
        'Physical Test Lab',
        'Record your event results',
        todayRecord('assessment'),
        () => openPage(c, const PhysicalPage()),
      ),
      (
        Icons.spa_outlined,
        'Recovery',
        'Review today’s training and recovery',
        todayRecord('checkin'),
        showTraining,
      ),
    ];
    final remaining = p.testDate?.difference(app.today).inDays;
    final done = app.thisWeek.where(app.done).length,
        total = app.thisWeek.length;
    final resume = app.data('draft', 'workout').isNotEmpty;
    final next =
        app
            .records('calendar')
            .where((r) => time(r.data['date'])?.isBefore(app.today) == false)
            .toList()
          ..sort((a, b) => '${a.data['date']}'.compareTo('${b.data['date']}'));
    final recent = app
        .records('run')
        .where(
          (r) =>
              time(
                r.data['at'],
              )?.isAfter(app.today.subtract(const Duration(days: 7))) ==
              true,
        );
    final km =
        recent.fold<double>(0, (n, r) => n + (number(r.data['metres']) ?? 0)) /
        1000;
    return PageBody(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              MaterialLocalizations.of(c).formatFullDate(app.today),
              style: c.type.labelMedium?.copyWith(
                color: c.colors.onSurfaceVariant,
              ),
            ),
            if (remaining != null && remaining >= 0)
              Text(
                tr(c, '{days} days to test', {'days': remaining}),
                style: c.type.labelMedium?.copyWith(
                  color: c.colors.secondary,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        ),
        space(4),
        Text(
          s == null
              ? tr(c, app.rules.track['title'] as String)
              : tr(c, '{track} · Week {week}', {
                  'track': tr(c, app.rules.track['title'] as String),
                  'week': s.week,
                }),
          style: c.type.labelMedium?.copyWith(color: c.colors.onSurfaceVariant),
        ),
        space(8),
        Text(
          p.name.isEmpty
              ? tr(c, 'Your preparation')
              : tr(c, 'Ready, {name}?', {'name': p.name}),
          style: c.type.headlineLarge,
        ),
        space(12),
        if (app.data('draft', 'run').isNotEmpty)
          TileAction(
            Icons.restore_rounded,
            'Resume your run',
            'A run is saved on this device.',
            () => openPage(c, const RunPage()),
          ),
        WorkoutHero(
          session: s,
          today: scheduled != null,
          resume: resume,
          complete: complete,
          start: !resume && (s == null || complete)
              ? null
              : () => openWorkout(c, s),
          fallback: showTraining,
        ),
        space(8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Metric('$done/$total', 'Weekly consistency'),
                    if (total > 0) ...[
                      space(8),
                      Row(
                        children: [
                          for (var index = 0; index < total; index++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 3,
                                ),
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(2),
                                    color: index < done
                                        ? c.colors.secondary
                                        : c.colors.outlineVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: Metric(
                  best == null ? '—' : elapsedText(best),
                  tr(c, 'Best {distance} m', {
                    'distance': app.rules.run.metres?.round() ?? '—',
                  }),
                ),
              ),
            ),
          ],
        ),
        space(20),
        Row(
          children: [
            const Expanded(child: LineTitle('Daily objectives')),
            Text(
              tr(c, '{done}/{total} done', {
                'done': objectives.where((row) => row.$4).length,
                'total': objectives.length,
              }),
              style: c.type.labelSmall,
            ),
          ],
        ),
        for (final (icon, title, description, done, action) in objectives)
          TileAction(
            done ? Icons.check_circle_outline : icon,
            title,
            done ? 'Completed today' : description,
            action,
            tint: done ? c.colors.secondary : null,
          ),
        TileAction(
          Icons.directions_run_rounded,
          'GPS run',
          tr(c, '{distance} km in the last 7 days', {
            'distance': km.toStringAsFixed(1),
          }),
          () => openPage(c, const RunPage()),
        ),
        space(20),
        const LineTitle('Coming up'),
        TileAction(
          Icons.event_available_outlined,
          next.firstOrNull?.data['title'] as String? ?? 'Recruitment calendar',
          next.isEmpty
              ? 'Add dates from your notice or call letter'
              : shortDate(c, time(next.first.data['date'])!),
          () => openPage(c, const CalendarPage()),
        ),
        TileAction(
          Icons.checklist_rounded,
          'Document checklist',
          'Review requirements for your entry',
          () => openPage(c, const ChecklistPage()),
        ),
      ],
    );
  }
}

class WorkoutHero extends StatelessWidget {
  const WorkoutHero({
    super.key,
    required this.session,
    required this.today,
    required this.resume,
    required this.complete,
    required this.start,
    required this.fallback,
  });
  final Session? session;
  final bool today, resume, complete;
  final VoidCallback? start;
  final VoidCallback fallback;

  @override
  Widget build(BuildContext c) => Panel(
    padding: EdgeInsets.zero,
    color: c.colors.surfaceContainerHigh,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1.85,
          child: Image.asset(
            'assets/tracks/workout-track.webp',
            fit: BoxFit.cover,
            semanticLabel: tr(c, 'Runner on a stadium track at sunrise'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(
                  c,
                  complete
                      ? 'Workout complete'
                      : session?.rest == true
                      ? 'Recovery day'
                      : today
                      ? 'Today’s workout'
                      : 'Next session',
                ),
                style: c.type.labelMedium?.copyWith(color: c.colors.primary),
              ),
              space(4),
              Text(
                tr(c, session?.kind ?? 'View training plan'),
                style: c.type.titleLarge,
              ),
              if (session case final s?)
                Text(
                  tr(c, '{count} min · {phase} · {intensity}', {
                    'count': s.minutes,
                    'phase': tr(c, s.phase),
                    'intensity': tr(c, s.intensity),
                  }),
                  style: c.type.bodySmall,
                ),
              space(10),
              FilledButton.icon(
                onPressed: start ?? fallback,
                icon: Icon(
                  start == null
                      ? Icons.calendar_today_outlined
                      : Icons.play_circle_outline,
                ),
                label: Text(
                  tr(
                    c,
                    resume
                        ? 'Resume workout'
                        : start == null
                        ? 'View training plan'
                        : session?.rest == true
                        ? 'Begin recovery'
                        : today
                        ? 'Start workout'
                        : 'View upcoming workout',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

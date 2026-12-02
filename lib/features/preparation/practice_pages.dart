import 'dart:async';
import 'package:flutter/material.dart';
import '../../app/scope.dart';
import '../../app/model.dart';
import '../../core/catalog.dart';
import '../../core/repository.dart';
import '../../core/ui.dart';
import '../profile/profile_page.dart';
import '../running/track.dart';
import 'exams.dart';
import 'free_sample.dart';
import 'editorial_page.dart';
import 'taxonomy.dart';

class PracticePicker extends StatefulWidget {
  const PracticePicker({super.key});

  @override
  State<PracticePicker> createState() => _PracticePickerState();
}

class _PracticePickerState extends State<PracticePicker> {
  bool refreshing = false, opening = false;

  Future<void> refresh(AppModel app) async {
    if (refreshing) return;
    setState(() => refreshing = true);
    try {
      final previous = app.data('contentSync', 'practice')['version'];
      var offset = 0;
      String? version;
      final sets = <Json>[];
      while (true) {
        final endpoint = Uri(
          path: '/v1/content',
          queryParameters: {
            'offset': '$offset',
            if (offset == 0 && previous is String) 'known': previous,
          },
        );
        final response = await app.api.get(endpoint.toString());
        final received = response['catalogVersion'];
        if (offset == 0 &&
            response['version'] == 1 &&
            response['notModified'] == true &&
            received == previous) {
          if (mounted) message(context, 'Your offline practice is up to date.');
          return;
        }
        if (offset > 0 && received != version) {
          throw const FormatException('Catalog changed during download');
        }
        version = received is String ? received : null;
        sets.addAll(publishedSets(response));
        final next = response['nextOffset'];
        if (next == null) break;
        if (next is! int || next <= offset || next > 30 || version == null) {
          throw const FormatException('Invalid catalog page');
        }
        offset = next;
      }
      if (sets.isEmpty) {
        if (mounted) message(context, 'No new reviewed content is available.');
        return;
      }
      await app.change(
        write: [
          for (final set in sets)
            if ((number(set['revision']) ?? 0) >=
                (number(
                      app.data('published', set['id'] as String)['revision'],
                    ) ??
                    0))
              Record('published', set['id'] as String, set),
          Record('contentSync', 'practice', {
            'at': app.clock().toIso8601String(),
            if (version != null) 'version': version,
          }),
        ],
      );
      if (mounted) message(context, 'Offline practice content updated');
    } catch (_) {
      if (mounted)
        message(
          context,
          'Could not refresh. Your downloaded practice is still available.',
        );
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), track = app.candidate!.track;
    final pack = app.catalog.pack(track);
    final bank = validQuestions([
      ...app.catalog.questions(track),
      for (final item in app.records('published'))
        for (final q in validQuestions(item.data['questions']))
          if (q.appliesTo(track, pack)) q.data,
    ], distinctPrompts: true);
    final drafts = app.data('draft', 'exam');
    final saved = app.records('exam');
    final pattern = switch (track) {
      'ssc_gd' => sscGd2026,
      'afcat' => afcat2026,
      _ => null,
    };
    List<Question> relevantQuestions(Json data) {
      final items = validQuestions(
        data['questions'],
      ).where((q) => q.appliesTo(track, pack)).toList();
      final required = data['patternId'] == pattern?.id
          ? pattern?.language
          : null;
      final local = items
          .where((q) => q.hasLanguage(required ?? app.locale))
          .toList();
      if (required != null) return local;
      return local.isNotEmpty
          ? local
          : items.where((q) => q.hasLanguage('en')).toList();
    }

    final published = app
        .records('published')
        .where((item) => relevantQuestions(item.data).isNotEmpty)
        .toList();
    final publishedToday = published
        .where(
          (item) =>
              item.data['date'] == dayKey(app.today) &&
              item.data['patternId'] == null,
        )
        .firstOrNull;
    final sync = time(app.data('contentSync', 'practice')['at']);

    final revision = revisionQueue(
      saved.take(200).map((r) => r.data),
    ).values.where((row) => row.question.appliesTo(track, pack)).toList();
    final wrong = revision
        .where((row) => row.streak == 0)
        .map((row) => row.question)
        .toList();
    final due = revision
        .where((row) => !row.due.isAfter(app.today))
        .map((row) => row.question)
        .toList();
    final weakTopics = <String, List<Question>>{};
    for (final q in wrong) {
      weakTopics.putIfAbsent(q.topicId, () => []).add(q);
    }
    final weak =
        (weakTopics.values.toList()
              ..sort((a, b) => b.length.compareTo(a.length)))
            .firstOrNull;
    final sample = FreeSample.forTrack(app.catalog, track);
    final completed = app.completedSample(sample.id);
    final resumeSample =
        FreeSample.fromAttempt(app.catalog, drafts) == sample.id;
    final daily = publishedToday == null
        ? dailyQuestions(app.catalog, track, app.clock(), language: app.locale)
        : relevantQuestions(publishedToday.data);
    final bookmarks = validQuestions(
      app.records('bookmark').map((r) => r.data).toList(),
    ).take(30).toList();

    Future<void> open(
      String label,
      List<Question> questions, {
      int? minutes,
      bool premium = true,
      Json marking = practiceMarking,
      String? language,
      String? sampleId,
    }) async {
      if (opening) return;
      opening = true;
      try {
        if (sampleId != null && app.completedSample(sampleId).isNotEmpty) {
          await openPage(c, ExamResult(data: app.completedSample(sampleId)));
          return;
        }
        if (premium && !app.paid) {
          await openPage(c, const PassesPage());
          return;
        }
        if (questions.isEmpty) {
          message(c, 'No published questions in this selection.');
          return;
        }
        final active = app.data('draft', 'exam');
        if (active.isNotEmpty) {
          if (sampleId != null &&
              FreeSample.fromAttempt(app.catalog, active) == sampleId) {
            await openPage(c, const AttemptPage());
            return;
          }
          final choice = await showDialog<bool>(
            context: c,
            builder: (dialog) => AlertDialog(
              title: Text(tr(dialog, 'Another attempt is in progress')),
              content: Text(
                tr(dialog, 'Resume {attempt} or replace its saved draft.', {
                  'attempt': tr(
                    dialog,
                    active['label'] as String? ?? 'Written practice',
                  ),
                }),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: Text(tr(dialog, 'Cancel')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(tr(dialog, 'Resume existing attempt')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: Text(tr(dialog, 'Discard and start')),
                ),
              ],
            ),
          );
          if (choice == null || !c.mounted) return;
          if (choice) {
            await openPage(c, const AttemptPage());
            return;
          }
          if (!await confirmAction(
                c,
                'Discard attempt?',
                'This attempt will be removed from your device.',
                'Discard',
              ) ||
              !c.mounted)
            return;
        }
        final now = app.clock();
        final stamp = now.microsecondsSinceEpoch.toString();
        var id = stamp, suffix = 0;
        while (app.data('exam', id).isNotEmpty || active['id'] == id) {
          id = '$stamp-${++suffix}';
        }
        final exam = ExamClock(
          id,
          label,
          questions,
          now,
          minutes ?? questions.length,
          track: track,
          lastViewed: now,
          marking: marking,
          language: language ?? app.locale,
          attemptType: sampleId == null ? 'practice' : sampleAttempt,
          sampleId: sampleId,
        );
        await app.store('draft', 'exam', exam.toJson());
        if (c.mounted) await openPage(c, AttemptPage(initial: exam));
      } catch (_) {
        if (c.mounted) message(c, 'Practice answers could not be saved.');
      } finally {
        opening = false;
      }
    }

    Widget section(
      String title,
      String subtitle,
      IconData icon,
      List<Widget> children,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          leading: Icon(icon, color: c.colors.secondary),
          title: Text(tr(c, title), style: c.type.titleMedium),
          subtitle: Text(tr(c, subtitle)),
          children: children,
        ),
      ),
    );

    String availability(int n) => tr(c, '{count} questions', {'count': n});
    final priority = [
      'mathematics',
      'reasoning',
      'general_knowledge',
      'language',
    ];
    List<Question> forSubject(String id) => id == 'language'
        ? bank
              .where(
                (q) => ['english', 'hindi', 'marathi'].contains(q.subjectId),
              )
              .toList()
        : filterPractice(bank, subject: id);
    final featured = [
      for (final id in priority)
        if (forSubject(id).isNotEmpty) id,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Written preparation'))),
      body: PageBody(
        children: [
          Text(
            tr(c, app.rules.track['title'] as String),
            style: c.type.bodyMedium,
          ),
          space(12),
          if (drafts.isNotEmpty && (!resumeSample || completed.isEmpty))
            TileAction(
              Icons.play_circle_outline,
              'Resume practice',
              drafts['label'] as String? ?? 'A timed attempt is in progress.',
              () => openPage(c, const AttemptPage()),
            ),
          Panel(
            color: c.colors.surfaceContainerHigh,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr(c, 'Daily practice'),
                  style: c.type.labelMedium?.copyWith(
                    color: c.colors.secondary,
                  ),
                ),
                space(4),
                Text(tr(c, 'Today’s question set'), style: c.type.titleLarge),
                Text(availability(daily.length), style: c.type.bodySmall),
                space(12),
                FilledButton(
                  onPressed: daily.isEmpty
                      ? null
                      : () => open(
                          'Daily practice',
                          daily,
                          minutes:
                              publishedToday?.data['durationMinutes'] as int?,
                        ),
                  child: Text(
                    tr(c, app.paid ? 'Start practice' : 'View access passes'),
                  ),
                ),
              ],
            ),
          ),
          space(20),
          LineTitle(
            'Practice by subject',
            action: 'View all',
            onAction: () async {
              final selected = await showDialog<(List<Question>, String?)>(
                context: c,
                builder: (_) =>
                    _PracticeOptions(bank: bank, initialLanguage: app.locale),
              );
              if (selected != null && c.mounted)
                await open(
                  'Custom practice',
                  selected.$1,
                  language: selected.$2,
                );
            },
          ),
          for (var index = 0; index < featured.length; index += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (var i = index; i < index + 2; i++) ...[
                    if (i > index) const SizedBox(width: 8),
                    Expanded(
                      child: i >= featured.length
                          ? const SizedBox()
                          : Material(
                              color: c.colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  final id = featured[i];
                                  open(
                                    subjectLabels[id] ?? 'Language',
                                    forSubject(id).take(20).toList(),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        [
                                          Icons.calculate_outlined,
                                          Icons.psychology_outlined,
                                          Icons.public_outlined,
                                          Icons.translate_rounded,
                                        ][priority.indexOf(featured[i])],
                                        color: c.colors.secondary,
                                      ),
                                      space(4),
                                      Text(
                                        tr(
                                          c,
                                          subjectLabels[featured[i]] ??
                                              'Language',
                                        ),
                                        style: c.type.titleSmall,
                                      ),
                                      Text(
                                        availability(
                                          forSubject(featured[i]).length,
                                        ),
                                        style: c.type.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          TextButton(
            onPressed: () async {
              final selected = await showDialog<(List<Question>, String?)>(
                context: c,
                builder: (_) =>
                    _PracticeOptions(bank: bank, initialLanguage: app.locale),
              );
              if (selected != null && c.mounted)
                await open(
                  'Custom practice',
                  selected.$1,
                  language: selected.$2,
                );
            },
            child: Text(tr(c, 'Custom practice')),
          ),
          space(12),
          const LineTitle('Examination preparation'),
          section(
            'Mock examinations',
            published.isEmpty
                ? 'No reviewed papers downloaded'
                : 'Recruitment-specific papers',
            Icons.assignment_outlined,
            [
              if (track == 'mahapolice')
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const LineTitle('Maharashtra Police written syllabus'),
                      Text(tr(c, '90 minutes · 100 marks · Marathi')),
                      for (final subject in [
                        'Mathematics',
                        'General Knowledge',
                        'Reasoning',
                        'Marathi grammar',
                      ])
                        Text(tr(c, subject)),
                      TextButton(
                        onPressed: () async {
                          try {
                            await app.device.browse(
                              'https://www.mahapolice.gov.in/pdfs/recruitment/23062022.pdf',
                            );
                          } catch (_) {
                            if (c.mounted)
                              message(c, 'Could not open this link');
                          }
                        },
                        child: Text(tr(c, 'Open source')),
                      ),
                    ],
                  ),
                ),
              if (pattern != null)
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LineTitle(pattern.title),
                      Text(
                        tr(c, '{count} questions · {minutes} min', {
                          'count': pattern.size,
                          'minutes': pattern.minutes,
                        }),
                      ),
                      Text(
                        tr(c, '+{right} correct · −{wrong} incorrect', {
                          'right': pattern.right,
                          'wrong': pattern.wrong,
                        }),
                      ),
                      for (final section in pattern.sections.entries)
                        Text(
                          [
                            tr(
                              c,
                              subjectLabels[section.key] ?? 'English or Hindi',
                            ),
                            if (section.value > 0) '${section.value}',
                          ].join(' · '),
                        ),
                      TextButton(
                        onPressed: () async {
                          try {
                            await app.device.browse(pattern.source);
                          } catch (_) {
                            if (c.mounted)
                              message(c, 'Could not open this link');
                          }
                        },
                        child: Text(tr(c, 'Open source')),
                      ),
                      if (!published.any(
                        (item) =>
                            item.data['patternId'] == pattern.id &&
                            pattern.matches(relevantQuestions(item.data)),
                      ))
                        Text(
                          tr(
                            c,
                            'A reviewed full-length mock is not yet available.',
                          ),
                        ),
                    ],
                  ),
                ),
              for (final item in published)
                Builder(
                  builder: (context) {
                    final questions = relevantQuestions(item.data);
                    final full =
                        pattern != null &&
                        item.data['patternId'] == pattern.id &&
                        pattern.matches(questions);
                    final title =
                        item.data['title'] as String? ?? 'Published practice';
                    return TileAction(
                      Icons.assignment_outlined,
                      title,
                      full ? pattern.title : item.data['date'] as String? ?? '',
                      () => open(
                        title,
                        questions,
                        minutes: full
                            ? pattern.minutes
                            : (item.data['durationMinutes'] as int? ?? 30)
                                  .clamp(1, 180),
                        marking: full ? pattern.marking : practiceMarking,
                        language: full ? pattern.language : null,
                      ),
                    );
                  },
                ),
              if (published.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    tr(c, 'A reviewed full-length mock is not yet available.'),
                  ),
                ),
            ],
          ),
          TileAction(
            Icons.newspaper_outlined,
            'Current affairs',
            'Reviewed briefs and sources',
            () => openPage(c, const EditorialPage()),
          ),
          section(
            'Revision centre',
            'Mistakes and spaced revision',
            Icons.replay_rounded,
            [
              TileAction(
                Icons.replay_rounded,
                'Review mistakes',
                availability(wrong.length),
                wrong.isEmpty
                    ? null
                    : () => open(
                        'Review mistakes',
                        wrong.take(20).toList(),
                        premium: false,
                      ),
              ),
              TileAction(
                Icons.calendar_today_outlined,
                'Spaced revision',
                tr(c, '{count} questions due today', {'count': due.length}),
                due.isEmpty
                    ? null
                    : () => open(
                        'Spaced revision',
                        due.take(20).toList(),
                        premium: false,
                      ),
              ),
              if (weak != null)
                TileAction(
                  Icons.insights_outlined,
                  'Focus topic',
                  weak.first.topic,
                  () => open(
                    weak.first.topic,
                    weak.take(20).toList(),
                    premium: false,
                  ),
                ),
            ],
          ),
          TileAction(
            Icons.bookmark_border,
            'Bookmarks',
            availability(bookmarks.length),
            bookmarks.isEmpty
                ? null
                : () => open('Bookmarks', bookmarks, premium: false),
          ),
          if (!app.paid || completed.isNotEmpty)
            if (completed.isEmpty)
              TileAction(
                Icons.article_outlined,
                'Free sample',
                resumeSample
                    ? 'A timed attempt is in progress.'
                    : availability(sample.questions.length),
                () => open(
                  'Free sample',
                  sample.questions,
                  premium: false,
                  sampleId: sample.id,
                ),
              )
            else
              Panel(
                color: c.colors.secondaryContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LineTitle('Free sample completed'),
                    Text(
                      tr(c, '{right} of {total} correct', {
                        'right': completed['right'] ?? 0,
                        'total': completed['total'] ?? 0,
                      }),
                    ),
                    Text(
                      tr(c, '{count} answered', {
                        'count': object(completed['answers']).length,
                      }),
                    ),
                    if (time(completed['at']) case final date?)
                      Text(shortDate(c, date)),
                    Wrap(
                      spacing: 6,
                      children: [
                        TextButton(
                          onPressed: () =>
                              openPage(c, ExamResult(data: completed)),
                          child: Text(tr(c, 'Review answers')),
                        ),
                        if (!app.paid)
                          TextButton(
                            onPressed: () => openPage(c, const PassesPage()),
                            child: Text(tr(c, 'View access passes')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          space(14),
          section(
            'Offline content',
            sync == null
                ? 'Bundled questions available offline'
                : tr(c, 'Last downloaded {date}', {'date': shortDate(c, sync)}),
            Icons.download_outlined,
            [
              if (refreshing) const LinearProgressIndicator(),
              if (app.api.configured)
                TextButton(
                  onPressed: refreshing ? null : () => refresh(app),
                  child: Text(tr(c, 'Refresh published content')),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(tr(c, 'Bundled questions available offline')),
                ),
            ],
          ),
          section(
            'Practice history',
            'Review results and subject accuracy',
            Icons.history_rounded,
            [
              for (final r in saved.take(15))
                TileAction(
                  Icons.history_rounded,
                  r.data['label'] as String? ?? 'Previous practice',
                  tr(c, '{right} of {total} correct', {
                    'right': r.data['right'] ?? 0,
                    'total': r.data['total'] ?? 0,
                  }),
                  () => openPage(c, ExamResult(data: r.data)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PracticeOptions extends StatefulWidget {
  const _PracticeOptions({required this.bank, required this.initialLanguage});
  final List<Question> bank;
  final String initialLanguage;

  @override
  State<_PracticeOptions> createState() => _PracticeOptionsState();
}

class _PracticeOptionsState extends State<_PracticeOptions> {
  String? subject, topic, difficulty;
  late String? language = widget.initialLanguage;
  int count = 10;

  @override
  Widget build(BuildContext c) {
    final subjects = widget.bank.map((q) => q.subjectId).toSet().toList()
      ..sort();
    final topics = {
      for (final q in filterPractice(widget.bank, subject: subject))
        q.topicId: q.topic,
    };
    final available = filterPractice(
      widget.bank,
      subject: subject,
      topic: topic,
      language: language,
      difficulty: difficulty,
    );
    Widget pick(
      String label,
      String? selected,
      Map<String, String> values,
      void Function(String?) change,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label:$selected'),
        isExpanded: true,
        decoration: InputDecoration(labelText: tr(c, label)),
        initialValue: selected ?? '',
        items: [
          for (final entry in values.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(tr(c, entry.value), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) =>
            setState(() => change(value == '' ? null : value)),
      ),
    );
    return AlertDialog(
      title: Text(tr(c, 'Custom practice')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pick(
              'Subject',
              subject,
              {
                '': 'All subjects',
                for (final id in subjects) id: subjectLabels[id]!,
              },
              (value) {
                subject = value;
                topic = null;
              },
            ),
            pick('Topic', topic, {
              '': 'All topics',
              ...topics,
            }, (value) => topic = value),
            pick('Question language', language, {
              '': 'Any language',
              'en': 'English',
              'hi': 'Hindi',
              'mr': 'Marathi',
            }, (value) => language = value),
            pick('Difficulty', difficulty, {
              '': 'Any difficulty',
              'easy': 'Easy',
              'standard': 'Standard',
              'hard': 'Hard',
              'mixed': 'Mixed',
            }, (value) => difficulty = value),
            Wrap(
              spacing: 8,
              children: [
                for (final size in [5, 10, 20, 40])
                  ChoiceChip(
                    label: Text('$size'),
                    selected: count == size,
                    onSelected: (_) => setState(() => count = size),
                  ),
              ],
            ),
            Text(
              tr(
                c,
                available.length < count
                    ? 'Only {count} matching questions available'
                    : '{count} questions',
                {'count': available.length < count ? available.length : count},
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(tr(c, 'Cancel')),
        ),
        FilledButton(
          onPressed: available.isEmpty
              ? null
              : () {
                  available.shuffle();
                  Navigator.pop(c, (
                    available.take(count).toList(),
                    language ?? widget.initialLanguage,
                  ));
                },
          child: Text(
            tr(
              c,
              available.length < count
                  ? 'Start with {count} questions'
                  : 'Start practice',
              {'count': available.length},
            ),
          ),
        ),
      ],
    );
  }
}

class AttemptPage extends StatefulWidget {
  const AttemptPage({super.key, this.initial});
  final ExamClock? initial;
  @override
  State<AttemptPage> createState() => _AttemptState();
}

class _AttemptState extends State<AttemptPage> with WidgetsBindingObserver {
  ExamClock? exam;
  Timer? clock;
  bool submitted = false;
  bool retryRequired = false;
  late final DateTime openedAt;
  final elapsed = Stopwatch();
  Future<void> pendingSave = Future.value();

  DateTime now() {
    final wall = VardiScope.read(context).clock();
    final projected = openedAt.add(elapsed.elapsed);
    return wall.isAfter(projected) ? wall : projected;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    exam = widget.initial;
    final data = VardiScope.read(context).data('draft', 'exam');
    if (exam == null && data.isNotEmpty) {
      try {
        exam = ExamClock.restore(data);
      } catch (_) {}
    }
    final wall = VardiScope.read(context).clock();
    final previous = exam?.observedAt;
    openedAt = previous != null && previous.isAfter(wall) ? previous : wall;
    elapsed.start();
    exam?.lastViewed = exam?.bounded(now());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await persist();
      if (mounted) tick();
    });
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) tick();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    elapsed.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      exam?.lastViewed = exam?.bounded(now());
      tick();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(persist());
    }
  }

  void tick() {
    if (exam != null &&
        exam!.remaining(now()) == 0 &&
        !submitted &&
        !retryRequired) {
      unawaited(submit());
    }
    if (mounted) setState(() {});
  }

  Future<void> persist() {
    final attempt = exam;
    if (attempt == null || submitted) return pendingSave;
    attempt.touch(now());
    final snapshot = attempt.toJson();
    final app = VardiScope.read(context);
    return pendingSave = pendingSave.then((_) async {
      try {
        await app.store('draft', 'exam', snapshot);
      } catch (_) {
        if (mounted) message(context, 'Practice answers could not be saved.');
      }
    });
  }

  Future<void> submit() async {
    if (exam == null || submitted) return;
    final app = VardiScope.read(context), e = exam!;
    setState(() => submitted = true);
    final rule = e.marking.isNotEmpty
        ? e.marking
        : app.catalog.marking(e.track.isEmpty ? app.candidate!.track : e.track);
    final result = app.data('exam', e.id).isNotEmpty
        ? app.data('exam', e.id)
        : {
            ...e.score(
              number(rule['right']) ?? 1,
              number(rule['wrong']) ?? 0,
              now(),
            ),
            'marking': rule,
          };
    try {
      await pendingSave;
      final saved = await app.completeExam(e.id, result);
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => ExamResult(data: saved)),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          submitted = false;
          retryRequired = true;
        });
        message(context, 'Results could not be saved');
      }
    }
  }

  void update(void Function(ExamClock) change) {
    final attempt = exam!;
    if (submitted || attempt.remaining(now()) == 0) {
      tick();
      return;
    }
    setState(() => change(attempt));
    unawaited(persist());
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), e = exam;
    if (e == null)
      return Scaffold(
        appBar: AppBar(title: Text(tr(c, 'Written practice'))),
        body: PageBody(
          children: [
            const PageTitle('No saved attempt', 'Start a new practice set.'),
            OutlinedButton(
              onPressed: () async {
                await app.remove('draft', 'exam');
                if (c.mounted) Navigator.pop(c);
              },
              child: Text(tr(c, 'Close')),
            ),
          ],
        ),
      );
    final q = e.active,
        selected = e.answers[q.id],
        flag = e.flags.contains(q.id),
        bookmarked = app.data('bookmark', q.id).isNotEmpty;
    final locked = submitted || e.remaining(now()) == 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(c, e.label)),
        actions: [
          IconButton(
            tooltip: tr(c, 'Discard attempt'),
            icon: const Icon(Icons.close),
            onPressed: submitted
                ? null
                : () async {
                    if (await confirmAction(
                          c,
                          'Discard attempt?',
                          'This attempt will be removed from your device.',
                          'Discard',
                        ) &&
                        c.mounted) {
                      if (submitted) return;
                      setState(() => submitted = true);
                      try {
                        await pendingSave;
                        await app.remove('draft', 'exam');
                        if (c.mounted) Navigator.pop(c);
                      } catch (_) {
                        if (c.mounted) {
                          setState(() => submitted = false);
                          message(c, 'Practice answers could not be saved.');
                        }
                      }
                    }
                  },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Material(
          color: c.colors.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: locked || e.cursor == 0
                        ? null
                        : () => update((e) => e.jump(e.cursor - 1, now())),
                    child: Text(tr(c, 'Previous')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: submitted
                        ? null
                        : locked || e.cursor == e.questions.length - 1
                        ? () async {
                            if (locked ||
                                await confirmAction(
                                  c,
                                  'Submit practice?',
                                  'Your answers will be scored and saved.',
                                  'Submit',
                                )) {
                              if (c.mounted) await submit();
                            }
                          }
                        : () => update((e) => e.jump(e.cursor + 1, now())),
                    child: Text(
                      tr(
                        c,
                        locked || e.cursor == e.questions.length - 1
                            ? 'Submit practice'
                            : 'Next',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: PageBody(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(c, 'Question {number}', {'number': e.cursor + 1}) +
                      ' / ${e.questions.length}',
                  style: c.type.titleMedium,
                ),
              ),
              Metric(
                elapsedText(e.remaining(now())),
                'Time remaining',
                color: c.colors.primary,
              ),
            ],
          ),
          space(8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: e.answers.length / e.questions.length,
              minHeight: 6,
              color: c.colors.secondary,
              semanticsLabel: tr(c, 'Answered'),
            ),
          ),
          space(12),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(c, q.subject),
                  style: c.type.labelMedium?.copyWith(
                    color: c.colors.secondary,
                  ),
                ),
                space(6),
                Text(
                  q.localizedText(e.language ?? app.locale),
                  style: c.type.titleLarge,
                ),
                space(10),
                for (var i = 0; i < q.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Semantics(
                      selected: selected == i,
                      child: OutlinedButton(
                        onPressed: locked
                            ? null
                            : () => update((e) => e.answers[q.id] = i),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: selected == i
                              ? c.colors.surfaceContainerHighest
                              : null,
                          side: selected == i
                              ? BorderSide(color: c.colors.secondary, width: 2)
                              : null,
                          minimumSize: const Size.fromHeight(48),
                          alignment: AlignmentDirectional.centerStart,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${String.fromCharCode(65 + i)}.  ${q.localizedOptions(e.language ?? app.locale)[i]}',
                              ),
                            ),
                            if (selected == i)
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: c.colors.secondary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: locked || selected == null
                          ? null
                          : () => update((e) => e.answers.remove(q.id)),
                      child: Text(tr(c, 'Clear response')),
                    ),
                    TextButton(
                      onPressed: locked
                          ? null
                          : () => update((e) {
                              if (flag) {
                                e.flags.remove(q.id);
                              } else {
                                e.flags.add(q.id);
                              }
                            }),
                      child: Text(
                        tr(c, flag ? 'Marked for review' : 'Mark for review'),
                      ),
                    ),
                    IconButton(
                      tooltip: tr(
                        c,
                        bookmarked ? 'Remove bookmark' : 'Bookmark question',
                      ),
                      onPressed: () => bookmarked
                          ? app.remove('bookmark', q.id)
                          : app.store('bookmark', q.id, q.data),
                      icon: Icon(
                        bookmarked ? Icons.bookmark : Icons.bookmark_outline,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          space(12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(tr(c, 'Question palette')),
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 3,
                children: [
                  for (var i = 0; i < e.questions.length; i++)
                    Semantics(
                      label: tr(c, 'Question {number}', {'number': i + 1}),
                      value: [
                        tr(
                          c,
                          e.answers.containsKey(e.questions[i].id)
                              ? 'Answered'
                              : 'Unanswered',
                        ),
                        if (e.flags.contains(e.questions[i].id))
                          tr(c, 'Marked for review'),
                      ].join(', '),
                      selected: e.cursor == i,
                      child: IconButton(
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          backgroundColor: e.cursor == i
                              ? c.colors.primary
                              : e.answers.containsKey(e.questions[i].id)
                              ? c.colors.secondaryContainer
                              : c.colors.surfaceContainerHigh,
                          foregroundColor: e.cursor == i
                              ? c.colors.onPrimary
                              : null,
                        ),
                        onPressed: locked
                            ? null
                            : () => update((e) => e.jump(i, now())),
                        icon: Text(
                          e.flags.contains(e.questions[i].id)
                              ? '${i + 1} ◇'
                              : '${i + 1}',
                          style: c.type.labelLarge?.copyWith(
                            color: e.cursor == i
                                ? c.colors.onPrimary
                                : e.answers.containsKey(e.questions[i].id)
                                ? c.colors.onSecondaryContainer
                                : c.colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          space(12),
          if (!locked && e.cursor < e.questions.length - 1)
            TextButton(
              onPressed: () async {
                if (await confirmAction(
                      c,
                      'Submit practice?',
                      'Your answers will be scored and saved.',
                      'Submit',
                    ) &&
                    c.mounted) {
                  await submit();
                }
              },
              child: Text(tr(c, 'Submit practice')),
            ),
        ],
      ),
    );
  }
}

class ExamResult extends StatelessWidget {
  const ExamResult({super.key, required this.data});
  final Json data;
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c),
        correct = number(data['right']) ?? 0,
        wrong = number(data['wrong']) ?? 0;
    final accuracy = correct + wrong == 0
        ? '—'
        : '${(100 * correct / (correct + wrong)).round()}%';
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Practice results'))),
      body: PageBody(
        children: [
          PageTitle(
            'Practice results',
            data['label'] as String? ?? 'Previous practice',
          ),
          Panel(
            child: Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                if (data['marks'] != null)
                  Metric('${data['marks']} / ${data['maximum']}', 'Score'),
                Metric('${correct.round()}', 'Correct'),
                Metric('${wrong.round()}', 'Incorrect'),
                Metric(
                  '${((number(data['total']) ?? 0) - correct - wrong).round()}',
                  'Unattempted',
                ),
                Metric(accuracy, 'Accuracy'),
              ],
            ),
          ),
          space(),
          if (object(data['marking'])['title'] case final String title)
            Text(tr(c, title), style: c.type.bodySmall),
          const LineTitle('By subject'),
          for (final e in object(data['subjects']).entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr(c, subjectLabels[e.key] ?? e.key)),
              subtitle: object(e.value)['marks'] == null
                  ? null
                  : Text(
                      tr(c, 'Practice marks: {marks}', {
                        'marks': object(e.value)['marks'],
                      }),
                    ),
              trailing: Text(
                '${object(e.value)['right']}/${object(e.value)['total']}',
              ),
            ),
          space(),
          const LineTitle('Worked answers'),
          for (final q in objects(
            data['questions'],
          ).where(Question.valid).map(Question.new))
            ExpansionTile(
              title: Text(
                q.localizedText(data['language'] as String? ?? app.locale),
              ),
              subtitle: Text(
                tr(c, '{seconds}s on this question', {
                  'seconds': object(data['timings'])[q.id] ?? 0,
                }),
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      '${q.localizedOptions(data['language'] as String? ?? app.locale)[q.answer]}\n${q.explanation(data['language'] as String? ?? app.locale)}',
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

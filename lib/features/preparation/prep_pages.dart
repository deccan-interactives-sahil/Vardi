import 'package:flutter/material.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/ui.dart';
import 'practice_pages.dart';
import 'editorial_page.dart';
import 'physical_pages.dart';
export 'physical_pages.dart';
export 'practice_pages.dart';

class PreparePage extends StatelessWidget {
  const PreparePage({super.key});
  @override
  Widget build(BuildContext c) => PageBody(
    children: [
      const PageTitle(
        'Prepare',
        'Practise the written test and organise recruitment steps.',
      ),
      TileAction(
        Icons.fact_check_outlined,
        'Written practice',
        'Daily sets, subjects and revision',
        () => openPage(c, const PracticePicker()),
      ),
      TileAction(
        Icons.rule_outlined,
        'Recruitment standards',
        'Official notice and preliminary eligibility',
        () => openPage(c, const StandardsPage()),
      ),
      TileAction(
        Icons.calendar_month_outlined,
        'Recruitment calendar',
        'Track dates and set reminders',
        () => openPage(c, const CalendarPage()),
      ),
      TileAction(
        Icons.checklist_rounded,
        'Document checklist',
        'Prepare required certificates and review stages',
        () => openPage(c, const ChecklistPage()),
      ),
      TileAction(
        Icons.newspaper_outlined,
        'Current affairs',
        'Reviewed briefs and sources',
        () => openPage(c, const EditorialPage()),
      ),
      TileAction(
        Icons.campaign_outlined,
        'Published recruitment notices',
        'Source notices and official dates',
        () => openPage(c, const EditorialPage(notices: true)),
      ),
      TileAction(
        Icons.medical_services_outlined,
        'Medical and selection preparation',
        'Review the notice and questions for a clinician',
        () => openPage(c, const ChecklistPage(medical: true)),
      ),
    ],
  );
}

class StandardsPage extends StatelessWidget {
  const StandardsPage({super.key});
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c),
        p = app.candidate!,
        rule = app.rules,
        source = rule.source;
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Recruitment standards'))),
      body: PageBody(
        children: [
          PageTitle(rule.post['title'] as String, source['edition'] as String),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LineTitle('Preliminary eligibility'),
                Text(tr(c, rule.verificationLabel)),
                if (rule.eligibility['noticeStatus'] == 'closed')
                  Text(
                    tr(
                      c,
                      'Past intake. Check the current notice before applying.',
                    ),
                  ),
                if (rule.eligibility['checked'] case final String date)
                  Text(
                    tr(c, 'Eligibility fields checked {date}', {'date': date}),
                  ),
                Text(tr(c, rule.education['req'] as String? ?? '')),
                if (rule.birthWindow(p.category, pilotLicence: p.pilotLicence)
                    case (final first, final last))
                  Text('${shortDate(c, first)} – ${shortDate(c, last)}'),
                if (rule.eligibility.containsKey('birthWindows'))
                  Text(
                    tr(
                      c,
                      'The notice determines the birth-date window for each category.',
                    ),
                  ),
                if (p.zone.isNotEmpty)
                  Text(tr(c, 'Zone entered: {zone}', {'zone': p.zone})),
                if (p.category.isNotEmpty)
                  Text(
                    tr(c, 'Category entered: {category}', {
                      'category': p.category,
                    }),
                  ),
                for (final row in app.catalog.preliminary(p).entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(c, row.key)),
                    subtitle: Text(
                      tr(
                        c,
                        row.value == null
                            ? 'More information or source review needed'
                            : row.value == true
                            ? 'Meets bundled reference'
                            : 'Check against your notice',
                      ),
                    ),
                    leading: Icon(
                      row.value == true
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                    ),
                  ),
                Text(
                  tr(
                    c,
                    'Age relaxation, exemptions and medical decisions require confirmation from the recruiting authority.',
                  ),
                ),
              ],
            ),
          ),
          space(),
          FilledButton.icon(
            onPressed: () async {
              try {
                await app.device.browse(
                  rule.eligibility['ruleUrl'] as String? ??
                      source['url'] as String,
                );
              } catch (_) {
                if (c.mounted) message(c, 'Could not open this link');
              }
            },
            icon: const Icon(Icons.open_in_new_rounded),
            label: Text(tr(c, 'Open official notification')),
          ),
          if (source['checked'] != null)
            Text(
              tr(c, 'Source checked {date}', {
                'date': source['checked'] as String,
              }),
            ),
          space(),
          const LineTitle('Physical events'),
          Text(rule.note ?? ''),
          space(8),
          for (final e in rule.events)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(e.title),
              subtitle: Text(eventInfo(c, e)),
            ),
          OutlinedButton(
            onPressed: () => openPage(c, const PhysicalPage()),
            child: Text(tr(c, 'Physical Test Lab')),
          ),
        ],
      ),
    );
  }
}

class ChecklistPage extends StatelessWidget {
  const ChecklistPage({super.key, this.medical = false});
  final bool medical;
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), r = app.rules, p = app.candidate!;
    final rows = medical ? app.catalog.medical : app.catalog.documents(p);
    final prefix = '${r.key}:${medical ? 'med' : 'doc'}:';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr(
            c,
            medical
                ? 'Medical and selection preparation'
                : 'Document checklist',
          ),
        ),
      ),
      body: PageBody(
        children: [
          PageTitle(
            medical
                ? 'Review before your appointment'
                : 'Get your documents ready',
            r.source['edition'] as String,
          ),
          Text(
            tr(
              c,
              medical
                  ? 'Use the notice and take questions to a qualified clinician.'
                  : 'Check your call letter for originals, photocopies and category documents. Vardi saves checkmarks on this device.',
            ),
          ),
          space(10),
          for (final row in rows)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(row['title'] as String),
              subtitle: Text(row[medical ? 'check' : 'note'] as String? ?? ''),
              value: app.data('check', prefix + row['id'])['checked'] == true,
              onChanged: (v) => app.store('check', prefix + row['id'], {
                'checked': v == true,
              }),
            ),
          space(16),
          const LineTitle('Recruitment stages'),
          for (final stage in r.stages)
            ExpansionTile(
              title: Text(stage['title'] as String),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Text(stage['detail'] as String),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c);
    final rows = app.records('calendar')
      ..sort((a, b) => '${a.data['date']}'.compareTo('${b.data['date']}'));
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Recruitment calendar'))),
      body: PageBody(
        children: [
          const PageTitle(
            'Recruitment calendar',
            'Save dates from your own notifications and call letters.',
          ),
          FilledButton.icon(
            onPressed: () => edit(c),
            icon: const Icon(Icons.add),
            label: Text(tr(c, 'Add date')),
          ),
          space(14),
          if (rows.isEmpty)
            Panel(
              child: Text(
                tr(
                  c,
                  'No dates saved yet. Add an application deadline, test or preparation milestone.',
                ),
              ),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.data['title'] as String, style: c.type.titleMedium),
                    if (time(r.data['date']) case final day?)
                      Text(
                        '${shortDate(c, day)} · ${tr(c, r.data['source'] as String? ?? 'Personal')}',
                      ),
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          onPressed: () => edit(c, id: r.id, data: r.data),
                          child: Text(tr(c, 'Edit')),
                        ),
                        TextButton(
                          onPressed: () async {
                            final date = time(r.data['date']);
                            if (date == null) return;
                            try {
                              await app.device.calendar(
                                r.data['title'] as String,
                                date,
                              );
                            } catch (_) {
                              if (c.mounted)
                                message(c, 'Calendar app unavailable');
                            }
                          },
                          child: Text(tr(c, 'Open in calendar')),
                        ),
                        IconButton(
                          tooltip: tr(c, 'Delete date'),
                          onPressed: () async {
                            if (!await confirmAction(
                              c,
                              'Delete date?',
                              'The date and its local reminder will be removed.',
                              'Delete',
                            ))
                              return;
                            await app.remove('calendar', r.id);
                            try {
                              await app.device.removeReminder(r.id);
                            } catch (_) {}
                          },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> edit(BuildContext c, {String? id, Json? data}) async {
    final app = VardiScope.read(c),
        input = TextEditingController(text: data?['title'] as String? ?? '');
    var date = time(data?['date']) ?? app.today;
    var remind = data?['reminder'] == true;
    var origin = data?['source'] as String? ?? 'Personal';
    final result = await showDialog<bool>(
      context: c,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(tr(d, id == null ? 'Add date' : 'Edit date')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: input,
                  maxLength: 90,
                  decoration: InputDecoration(labelText: tr(d, 'Event title')),
                ),
                DropdownButtonFormField(
                  initialValue: origin,
                  decoration: InputDecoration(labelText: tr(d, 'Date status')),
                  items: ['Personal', 'Tentative', 'From my notice']
                      .map(
                        (item) => DropdownMenuItem(
                          value: item,
                          child: Text(tr(d, item)),
                        ),
                      )
                      .toList(),
                  onChanged: (item) {
                    if (item != null) set(() => origin = item);
                  },
                ),
                TextButton.icon(
                  onPressed: () async {
                    final chosen = await showDatePicker(
                      context: d,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2050),
                    );
                    if (chosen != null)
                      set(
                        () => date = DateTime.utc(
                          chosen.year,
                          chosen.month,
                          chosen.day,
                        ),
                      );
                  },
                  icon: const Icon(Icons.event_outlined),
                  label: Text(shortDate(d, date)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: remind,
                  onChanged: (v) => set(() => remind = v),
                  title: Text(tr(d, 'Remind me the day before')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr(d, 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (input.text.trim().isEmpty) {
                  message(d, 'Enter an event title');
                  return;
                }
                Navigator.pop(d, true);
              },
              child: Text(tr(d, 'Save date')),
            ),
          ],
        ),
      ),
    );
    final title = input.text.trim();
    input.dispose();
    if (result != true) return;
    final key = id ?? app.clock().microsecondsSinceEpoch.toString();
    await app.store('calendar', key, {
      'date': dayKey(date),
      'title': title,
      'source': origin,
      'reminder': remind,
    });
    try {
      if (remind) {
        await app.device.remind(key, title, date);
      } else {
        await app.device.removeReminder(key);
      }
    } catch (_) {
      if (c.mounted) {
        message(
          c,
          remind
              ? 'Date saved. Android could not schedule its reminder.'
              : 'Date saved. Android could not cancel its reminder.',
        );
      }
    }
  }
}

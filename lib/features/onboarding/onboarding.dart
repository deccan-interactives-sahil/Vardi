import 'package:flutter/material.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/ui.dart';
import '../training/training.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.edit = false, this.onBackup});
  final bool edit;
  final VoidCallback? onBackup;
  @override
  State<OnboardingPage> createState() => _SetupState();
}

class _SetupState extends State<OnboardingPage> {
  Candidate p = const Candidate();
  int step = 0;
  bool accepted = false, busy = false;
  final forms = List.generate(4, (_) => GlobalKey<FormState>());
  @override
  void initState() {
    super.initState();
    if (widget.edit) {
      p = VardiScope.read(context).candidate!;
      step = 1;
    }
  }

  void update(Json values, {bool refresh = false}) {
    if (refresh) {
      setState(() => p = p.update(values));
    } else {
      p = p.update(values);
    }
  }

  void back() {
    if (step > 0) {
      setState(() => step--);
    } else if (widget.edit) {
      Navigator.pop(context);
    }
  }

  Future<void> next() async {
    if (forms[step].currentState?.validate() != true) return;
    if (step < 3) {
      setState(() => step++);
      return;
    }
    if (!accepted && !widget.edit) return;
    setState(() => busy = true);
    try {
      await VardiScope.read(context).saveCandidate(p);
      if (mounted && widget.edit) Navigator.pop(context);
    } catch (_) {
      if (mounted)
        message(context, 'Vardi could not save your plan. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    BuildContext c,
    String label,
    String key,
    double? value,
    num min,
    num max,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: value?.toString().replaceFirst(RegExp(r'\.0$'), ''),
      onChanged: (raw) => update({key: double.tryParse(raw)}),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: tr(c, label),
        hintText: tr(c, 'Optional'),
      ),
      validator: (raw) {
        if (raw == null || raw.trim().isEmpty) return null;
        final n = double.tryParse(raw);
        return n != null && n.isFinite && n >= min && n <= max
            ? null
            : tr(c, 'Enter a value between {min} and {max}', {
                'min': min,
                'max': max,
              });
      },
    ),
  );
  Widget choice(
    BuildContext c,
    String label,
    String value,
    Map<String, String> options,
    void Function(String) changed,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      key: ValueKey('$label:$value'),
      initialValue: options.containsKey(value) ? value : options.keys.first,
      isExpanded: true,
      decoration: InputDecoration(labelText: tr(c, label)),
      items: options.entries
          .map(
            (e) => DropdownMenuItem(
              value: e.key,
              child: Text(
                tr(c, e.value),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v != null) changed(v);
      },
    ),
  );
  List<Widget> content(BuildContext c, Catalog catalog, TrackRules r) {
    if (step == 0)
      return [
        ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/tracks/army.webp',
                  fit: BoxFit.cover,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xf4152219), Color(0x982d432e)],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 42, 20, 21),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(c, 'Train. Prepare. Qualify.'),
                      style: c.type.headlineLarge?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    space(9),
                    Text(
                      tr(
                        c,
                        'A preparation plan built around your recruitment goal.',
                      ),
                      style: const TextStyle(color: Color(0xffe5efe2)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        space(),
        LineTitle(
          'Choose your recruitment track',
          action: widget.onBackup == null ? null : 'Import backup',
          onAction: widget.onBackup,
        ),
        for (final t in catalog.tracks)
          TileAction(
            ['navy', 'icg'].contains(t['id'])
                ? Icons.anchor_outlined
                : ['iaf', 'afcat'].contains(t['id'])
                ? Icons.airplanemode_active_rounded
                : Icons.shield_outlined,
            t['title'] as String,
            t['group'] as String,
            () => setState(() {
              p = p.update({
                'track': t['id'],
                'post': objects(t['posts']).first['id'],
                'option': '',
                'base': {},
              });
              step = 1;
            }),
          ),
      ];
    if (step == 1) {
      final options = {
        '': 'Select if applicable',
        for (final opt
            in (r.post['options'] as List? ?? []).whereType<String>())
          opt: opt,
      };
      if (p.track == 'up')
        options.addAll({
          'constable': 'Civil Police Constable',
          'si': 'Civil Police SI',
        });
      if (p.track == 'ssc_gd') options['ladakh'] = 'Ladakh PET category';
      if (p.track == 'crpf')
        options.addAll({
          'technical': 'Technical trades',
          'services': 'Services trades',
          'pioneer': 'Pioneer',
        });
      return [
        PageTitle('Your entry', r.track['title'] as String),
        choice(c, 'Post', p.post, {
          for (final row in objects(r.track['posts']))
            row['id'] as String: row['title'] as String,
        }, (v) => update({'post': v, 'option': '', 'base': {}}, refresh: true)),
        if (options.length > 1)
          choice(
            c,
            'Entry option',
            p.option,
            options,
            (v) => update({'option': v, 'base': {}}, refresh: true),
          ),
        Text(r.source['edition'] as String, style: c.type.bodySmall),
        space(12),
        TextFormField(
          maxLength: 40,
          initialValue: p.name,
          decoration: InputDecoration(
            labelText: tr(c, 'First name'),
            hintText: tr(c, 'Optional'),
          ),
          onChanged: (v) => update({'name': v.trim()}),
        ),
        choice(c, 'Recruitment standards', p.sex, {
          'M': 'Men',
          'F': 'Women',
        }, (v) => update({'sex': v, 'base': {}}, refresh: true)),
        field(c, 'Age in years', 'age', p.age, 16, 65),
        if (r.eligibility.containsKey('birthWindows')) ...[
          TileAction(
            Icons.calendar_today_outlined,
            'Date of birth',
            p.birthDate == null ? 'Optional' : shortDate(c, p.birthDate!),
            () async {
              final today = VardiScope.read(c).today;
              final date = await showDatePicker(
                context: c,
                initialDate: p.birthDate ?? DateTime(today.year - 22, 1, 1),
                firstDate: DateTime(1940),
                lastDate: DateTime(today.year, today.month, today.day),
              );
              if (date != null && mounted) {
                update({'birthDate': dayKey(date)}, refresh: true);
              }
            },
          ),
          if (p.birthDate != null)
            TextButton(
              onPressed: () => update({'birthDate': null}, refresh: true),
              child: Text(tr(c, 'Clear date')),
            ),
        ],
        if (r.eligibility['pilotLicenceRelaxation'] == true)
          choice(
            c,
            'Valid DGCA commercial pilot licence',
            p.pilotLicence == null ? '' : p.pilotLicence.toString(),
            {'': 'Not entered', 'true': 'Yes', 'false': 'No'},
            (value) => update({
              'pilotLicence': value == '' ? null : value == 'true',
            }, refresh: true),
          ),
        field(c, 'Height in cm', 'height', p.height, 100, 230),
        field(c, 'Weight in kg', 'weight', p.weight, 30, 220),
        choice(c, 'Education level', p.education, {
          for (final e in catalog.education.entries)
            e.key: object(e.value)['label'] as String? ?? e.key,
        }, (v) => update({'education': v}, refresh: true)),
        if (r.education['qualifiedBy'] != null)
          TileAction(
            Icons.school_outlined,
            'Date Class 10 was passed',
            p.educationDate == null
                ? 'Optional'
                : shortDate(c, p.educationDate!),
            () async {
              final today = VardiScope.read(c).today;
              final date = await showDatePicker(
                context: c,
                initialDate:
                    p.educationDate ??
                    (civilDate(r.education['qualifiedBy']) ?? today),
                firstDate: DateTime(1950),
                lastDate: today,
              );
              if (date != null && mounted) {
                update({'educationDate': dayKey(date)}, refresh: true);
              }
            },
          ),
        if (r.education['qualifiedBy'] != null && p.educationDate != null)
          TextButton(
            onPressed: () => update({'educationDate': null}, refresh: true),
            child: Text(tr(c, 'Clear date')),
          ),
        field(c, 'Education marks (%)', 'marks', p.marks, 0, 100),
        TextFormField(
          maxLength: 70,
          initialValue: p.zone,
          onChanged: (v) => update({'zone': v.trim()}),
          decoration: InputDecoration(
            labelText: tr(c, 'Recruitment zone'),
            hintText: tr(c, 'Optional'),
          ),
        ),
        choice(c, 'Candidate category', p.category, {
          for (final x in [
            '',
            'General',
            'OBC',
            'SC',
            'ST',
            'EWS',
            'NCC',
            'Sports',
          ])
            x: x.isEmpty ? 'Prefer not to say' : x,
        }, (v) => update({'category': v}, refresh: true)),
        Text(
          tr(c, 'Confirm category relaxations with the recruiting authority.'),
        ),
      ];
    }
    if (step == 2)
      return [
        const PageTitle(
          'Build your training plan',
          'Set a schedule that fits your week. You can log baseline results later.',
        ),
        choice(c, 'Experience', '${p.experience}', {
          '0': 'Beginner',
          '1': 'Intermediate',
          '2': 'Advanced',
        }, (v) => update({'experience': int.parse(v)}, refresh: true)),
        for (final (label, key, value, min, max, step) in [
          ('Training days per week', 'days', p.days, 3, 6, 1),
          ('Minutes available', 'minutes', p.minutes, 20, 60, 5),
          ('Weeks to prepare', 'weeks', p.weeks, 4, 26, 1),
        ])
          choice(c, label, '$value', {
            for (var i = min; i <= max; i += step) '$i': '$i',
          }, (v) => update({key: int.parse(v)}, refresh: true)),
        choice(c, 'Food preference', p.diet, {
          'veg': 'Vegetarian',
          'egg': 'Eggs included',
          'nonveg': 'Non-vegetarian',
        }, (v) => update({'diet': v}, refresh: true)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr(c, 'Access to a pull-up bar')),
          value: p.equipment,
          onChanged: (v) => update({'equipment': v}, refresh: true),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr(c, 'Supervised training ground')),
          value: p.supervised,
          onChanged: (v) => update({'supervised': v}, refresh: true),
        ),
        TileAction(
          Icons.event_outlined,
          'Confirmed test date',
          p.testDate == null ? 'Optional' : shortDate(c, p.testDate!),
          () async {
            final now = DateUtils.dateOnly(DateTime.now());
            final date = await showDatePicker(
              context: c,
              firstDate: now,
              lastDate: now.add(const Duration(days: 730)),
              initialDate: now,
            );
            if (date != null && mounted)
              update({
                'testDate': DateTime.utc(
                  date.year,
                  date.month,
                  date.day,
                ).toIso8601String(),
              }, refresh: true);
          },
        ),
        if (p.testDate != null)
          TextButton(
            onPressed: () => update({'testDate': null}, refresh: true),
            child: Text(tr(c, 'Clear date')),
          ),
        const LineTitle('Baseline results'),
        for (final e in r.events.where((e) => e.type != 'check'))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              key: ValueKey('base.${e.id}'),
              initialValue: p.base[e.id]?.toString(),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '${e.title} (${e.unit})',
                hintText: tr(c, 'Optional'),
              ),
              validator: (raw) {
                if (raw == null || raw.trim().isEmpty) return null;
                final n = double.tryParse(raw);
                return n != null && e.valid(n)
                    ? null
                    : tr(c, 'Enter a valid measurement');
              },
              onChanged: (raw) {
                final n = double.tryParse(raw), base = {...p.base};
                if (n != null && e.valid(n)) {
                  base[e.id] = n;
                } else {
                  base.remove(e.id);
                }
                update({'base': base});
              },
            ),
          ),
      ];
    final preview = const TrainingPlanner()
        .generate(p, r, VardiScope.read(c).today)
        .where((s) => !s.rest)
        .take(3);
    return [
      const PageTitle('Plan preview', 'Review your first training sessions.'),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.track['title'] as String, style: c.type.titleLarge),
            Text(r.source['edition'] as String),
            space(8),
            for (final s in preview)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.fitness_center, color: c.colors.secondary),
                title: Text(tr(c, s.kind)),
                subtitle: Text(shortDate(c, s.date)),
                trailing: Text(tr(c, '{count} min', {'count': s.minutes})),
              ),
          ],
        ),
      ),
      space(),
      Text(
        tr(
          c,
          'VARDI is an independent practice app. Check the official notice for eligibility and test requirements.',
        ),
      ),
      if (!widget.edit)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: accepted,
          onChanged: (v) => setState(() => accepted = v ?? false),
          title: Text(
            tr(
              c,
              'I understand that the recruiting authority determines eligibility and selection.',
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext c) {
    final catalog = VardiScope.read(c).catalog;
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (ok, _) {
        if (!ok) back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: step > 0 ? BackButton(onPressed: back) : null,
          title: const Brand(),
        ),
        body: SafeArea(
          top: false,
          child: Form(
            key: forms[step],
            child: PageBody(
              key: ValueKey(step),
              children: [
                if (step > 0) ...[
                  LinearProgressIndicator(
                    value: step / 3,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  space(18),
                ],
                ...content(c, catalog, catalog.rules(p)),
              ],
            ),
          ),
        ),
        bottomNavigationBar: step == 0
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(19, 7, 19, 12),
                  child: FilledButton(
                    onPressed: busy || (step == 3 && !widget.edit && !accepted)
                        ? null
                        : next,
                    child: Text(
                      tr(
                        c,
                        step == 3
                            ? (widget.edit
                                  ? 'Save profile and plan'
                                  : 'Start preparation')
                            : 'Continue',
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

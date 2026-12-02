import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/commerce.dart';
import '../../core/ui.dart';
import '../onboarding/onboarding.dart';
import 'migration.dart';
export 'food.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), p = app.candidate!;
    return PageBody(
      children: [
        PageTitle(
          'Profile',
          p.name.isEmpty ? app.rules.track['title'] as String : p.name,
        ),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                app.rules.track['title'] as String,
                style: c.type.titleLarge,
              ),
              space(4),
              Text(app.rules.source['edition'] as String),
              space(10),
              FilledButton(
                onPressed: () => openPage(c, const OnboardingPage(edit: true)),
                child: Text(tr(c, 'Edit profile and plan')),
              ),
            ],
          ),
        ),
        space(18),
        const LineTitle('Preferences'),
        Panel(
          child: Column(
            children: [
              DropdownButtonFormField(
                initialValue: app.theme,
                decoration: InputDecoration(labelText: tr(c, 'Appearance')),
                items: [
                  for (final (id, l) in [
                    ('system', 'Use device setting'),
                    ('light', 'Light'),
                    ('dark', 'Dark'),
                  ])
                    DropdownMenuItem(value: id, child: Text(tr(c, l))),
                ],
                onChanged: (v) {
                  if (v != null) app.setting('theme', v);
                },
              ),
              space(10),
              DropdownButtonFormField(
                initialValue: app.locale,
                decoration: InputDecoration(labelText: tr(c, 'Language')),
                items: [
                  for (final (id, l) in [
                    ('en', 'English'),
                    ('hi', 'हिन्दी'),
                    ('mr', 'मराठी'),
                  ])
                    DropdownMenuItem(value: id, child: Text(l)),
                ],
                onChanged: (v) {
                  if (v != null) app.setting('language', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr(c, 'Spoken workout and split cues')),
                subtitle: Text(tr(c, 'Uses installed offline voices')),
                value: app.voice,
                onChanged: (v) => app.setting('voice', v),
              ),
            ],
          ),
        ),
        space(16),
        TileAction(
          Icons.workspace_premium_outlined,
          'Passes and purchases',
          'Single Force, All-Access and restore',
          () => openPage(c, const PassesPage()),
        ),
        TileAction(
          Icons.privacy_tip_outlined,
          'Privacy and backup',
          'Import, export and manage data on this device',
          () => openPage(c, const BackupPage()),
        ),
        TileAction(
          Icons.support_agent_outlined,
          'Support',
          'Send feedback or get help with Vardi',
          () => openPage(c, const SupportPage()),
        ),
      ],
    );
  }
}

class PassesPage extends StatefulWidget {
  const PassesPage({super.key});
  @override
  State<PassesPage> createState() => _PassesState();
}

class _PassesState extends State<PassesPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = VardiScope.read(context);
      app.billing.start(
        app.catalog.tracks
            .map((t) => VardiBilling.force(t['id'] as String))
            .toSet(),
      );
    });
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c), billing = app.billing;
    final sku = VardiBilling.force(app.candidate!.track),
        product = billing.products[sku],
        all = billing.products[VardiBilling.all];
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Passes and purchases'))),
      body: PageBody(
        children: [
          const PageTitle(
            'Choose your access',
            'One-time Google Play purchases for complete training and written practice.',
          ),
          Panel(
            color: c.colors.surfaceContainer,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(c, 'Single Force Pass'), style: c.type.titleLarge),
                Text(app.rules.track['title'] as String),
                space(10),
                Text(
                  product?.price ?? '₹49',
                  style: numerals(c.type.headlineLarge),
                ),
                if (product == null) Text(tr(c, 'Reference price for India')),
                space(8),
                Text(
                  tr(
                    c,
                    'Full plan, offline subject practice and published sets for this track.',
                  ),
                ),
                space(11),
                FilledButton(
                  onPressed: app.paid || product == null || !billing.canPurchase
                      ? null
                      : () => billing.buy(sku),
                  child: Text(
                    tr(c, app.paid ? 'Access active' : 'Buy Single Force Pass'),
                  ),
                ),
              ],
            ),
          ),
          space(12),
          Panel(
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(tr(c, 'All-Access Pass')),
              subtitle: Text(
                '${all?.price ?? '₹99'} · ${tr(c, 'All 12 tracks')}',
              ),
              children: [
                Text(tr(c, 'Full preparation for every current track.')),
                TextButton(
                  onPressed: all == null || !billing.canPurchase
                      ? null
                      : () => billing.buy(VardiBilling.all),
                  child: Text(tr(c, 'Buy All-Access')),
                ),
              ],
            ),
          ),
          space(8),
          OutlinedButton(
            onPressed: billing.available ? billing.restore : null,
            child: Text(tr(c, 'Restore Play purchases')),
          ),
          if (billing.loading) const LinearProgressIndicator(),
          if (!app.api.configured)
            Text(tr(c, 'Purchase verification is unavailable in this build.')),
          if (billing.status != null) Text(tr(c, billing.status!)),
        ],
      ),
    );
  }
}

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override
  State<BackupPage> createState() => _BackupState();
}

class _BackupState extends State<BackupPage> {
  bool busy = false;
  Future<void> transfer(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } on FormatException {
      if (mounted)
        message(
          context,
          'This backup is damaged or uses an unsupported format.',
        );
    } catch (_) {
      if (mounted)
        message(context, 'Vardi could not complete this file operation.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> import(Uint8List bytes) async {
    final app = VardiScope.read(context);
    final catalog = app.catalog;
    final preview = await compute(
      (Uint8List file) => inspectBackup(file, catalog),
      bytes,
    );
    if (!mounted) return;
    final replace = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr(d, 'Backup preview')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(d, 'Records found in this backup')),
              space(8),
              if (preview.invalid > 0 || preview.duplicates > 0)
                Text(
                  tr(
                    d,
                    '{invalid} invalid or unsupported, {duplicates} duplicate',
                    {
                      'invalid': preview.invalid,
                      'duplicates': preview.duplicates,
                    },
                  ),
                ),
              for (final entry in preview.counts.entries)
                Text('${tr(d, entry.key)} · ${entry.value}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(tr(d, 'Cancel')),
          ),
          if (app.candidate != null)
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr(d, 'Merge history')),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr(d, 'Restore profile')),
          ),
        ],
      ),
    );
    if (replace == null) return;
    final count = await app.importPreview(preview, changeProfile: replace);
    if (mounted)
      message(
        context,
        count == 0
            ? 'No additional training records found'
            : tr(context, 'Imported {count} records', {'count': count}),
      );
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c);
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Privacy and backup'))),
      body: PageBody(
        children: [
          const PageTitle(
            'You control your data',
            'Your profile, training records and routes are saved on this device.',
          ),
          Panel(
            child: Text(
              tr(
                c,
                'Location is used during a run you start. Pause or finish to stop recording. You can change permissions in Android settings. A route export may include precise locations.',
              ),
            ),
          ),
          space(12),
          if (busy) const LinearProgressIndicator(),
          TileAction(
            Icons.file_open_outlined,
            'Import a training backup',
            'Supports Vardi 1.0.15 and Flutter backups',
            busy
                ? null
                : () => transfer(() async {
                    final bytes = await app.device.openFile();
                    if (bytes != null && mounted) await import(bytes);
                  }),
          ),
          TileAction(
            Icons.phonelink_setup_outlined,
            'Migrate from this phone',
            'Recover previous Vardi data from this installation',
            busy
                ? null
                : () => transfer(() async {
                    final raw = await app.device.legacySnapshot();
                    if (raw == null) {
                      if (mounted)
                        message(
                          c,
                          'No previous Vardi data found on this device.',
                        );
                      return;
                    }
                    if (mounted)
                      await import(Uint8List.fromList(utf8.encode(raw)));
                  }),
          ),
          for (final coordinates in [false, true])
            TileAction(
              Icons.download_outlined,
              coordinates
                  ? 'Export including routes'
                  : 'Export without route coordinates',
              coordinates
                  ? 'Share this file only with people you trust'
                  : 'Include profile, training results and history',
              busy
                  ? null
                  : () => transfer(() async {
                      if (coordinates &&
                          !await confirmAction(
                            c,
                            'Include route coordinates?',
                            'Location details will be included in this backup.',
                            'Export',
                          ))
                        return;
                      final contents = await app.export(
                        coordinates: coordinates,
                      );
                      if (await app.device.saveFile(
                            'vardi-${dayKey(app.today)}.json',
                            contents,
                          ) &&
                          c.mounted)
                        message(c, 'Training backup saved');
                    }),
            ),
          space(12),
          const LineTitle('Delete local data'),
          for (final (label, kinds) in [
            ('Delete saved runs', {'run', 'route'}),
            ('Delete physical assessments', {'assessment'}),
            (
              'Delete practice progress',
              {'exam', 'bookmark', 'legacy', 'sampleCompletion'},
            ),
            ('Delete calendar and checklists', {'calendar', 'check'}),
            ('Delete training history', {'completion', 'checkin', 'study'}),
          ])
            TileAction(
              Icons.delete_outline,
              label,
              'Remove records from this device',
              busy
                  ? null
                  : () async {
                      if (!await confirmAction(
                        c,
                        'Delete these records?',
                        'This action removes the selected records from the phone.',
                        'Delete',
                      ))
                        return;
                      await transfer(() async {
                        final rows = (await app.storage.list(
                          routes: kinds.contains('route'),
                        )).where((r) => kinds.contains(r.kind)).toList();
                        if (kinds.contains('calendar')) {
                          for (final r in rows.where(
                            (r) => r.kind == 'calendar',
                          )) {
                            try {
                              await app.device.removeReminder(r.id);
                            } catch (_) {}
                          }
                        }
                        await app.change(
                          delete: [
                            for (final r in rows) (r.kind, r.id),
                            if (kinds.contains('exam')) ('draft', 'exam'),
                          ],
                        );
                        if (mounted) message(c, 'Selected data deleted');
                      });
                    },
            ),
          TextButton(
            onPressed: () => openPage(c, const PrivacyPage()),
            child: Text(tr(c, 'Privacy policy')),
          ),
        ],
      ),
    );
  }
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(tr(c, 'Privacy policy'))),
    body: PageBody(
      children: [
        const PageTitle(
          'Privacy policy',
          'How Vardi uses and stores your information.',
        ),
        for (final (title, copy) in [
          (
            'Local training data',
            'Vardi stores your profile, workout history, assessments, practice results and location routes locally. You can import, export or delete these records in Privacy and backup. Vardi excludes this data from automatic Android backup.',
          ),
          (
            'GPS recording',
            'Precise location is used during a run you start. The ongoing notification remains visible while the foreground location service is running. Pause or finish to stop recording.',
          ),
          (
            'Purchases',
            'Google Play handles payment. If verification is configured, Vardi sends the product ID and purchase token to its service for ownership verification.',
          ),
          (
            'Support',
            'Sending a support message shares the text you enter. Email support@vardiprep.in to request help or deletion of support records.',
          ),
          (
            'Independence',
            'VARDI is independent from Indian government and recruitment authorities. Recruitment decisions are made by the relevant authority.',
          ),
        ]) ...[LineTitle(title), Text(tr(c, copy)), space(16)],
      ],
    ),
  );
}

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportState();
}

class _SupportState extends State<SupportPage> {
  final input = TextEditingController();
  bool busy = false;
  String? state;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c),
        saved = app.data('meta', 'ticket')['value'] as String?;
    return Scaffold(
      appBar: AppBar(title: Text(tr(c, 'Support'))),
      body: PageBody(
        children: [
          const PageTitle(
            'How can we help?',
            'You can contact Vardi about training, practice or purchases.',
          ),
          TextField(
            controller: input,
            maxLength: 2000,
            minLines: 4,
            maxLines: 7,
            decoration: InputDecoration(labelText: tr(c, 'Your message')),
          ),
          space(10),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (input.text.trim().isEmpty) {
                      message(c, 'Enter a message');
                      return;
                    }
                    setState(() => busy = true);
                    try {
                      if (app.api.configured) {
                        final response = await app.api.post('/v1/support', {
                          'category': 'App support',
                          'message': input.text.trim(),
                        });
                        await app.setting('ticket', response['id']);
                        if (mounted)
                          setState(() => state = response['status'] as String?);
                      } else {
                        await app.device.browse(
                          Uri(
                            scheme: 'mailto',
                            path: 'support@vardiprep.in',
                            queryParameters: {
                              'subject': 'Vardi support',
                              'body': input.text.trim(),
                            },
                          ).toString(),
                        );
                      }
                    } catch (_) {
                      if (c.mounted)
                        message(
                          c,
                          'Support could not be reached. Email support@vardiprep.in.',
                        );
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            child: Text(
              tr(c, app.api.configured ? 'Send feedback' : 'Open email draft'),
            ),
          ),
          if (saved != null && app.api.configured)
            TextButton(
              onPressed: () async {
                try {
                  final response = await app.api.get('/v1/support/$saved');
                  if (mounted)
                    setState(() => state = response['status'] as String?);
                } catch (_) {
                  if (c.mounted) message(c, 'Support status is unavailable');
                }
              },
              child: Text(tr(c, 'Check ticket status')),
            ),
          if (state != null) Text(tr(c, state!)),
        ],
      ),
    );
  }
}

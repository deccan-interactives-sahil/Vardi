import 'package:flutter/material.dart';
import '../../app/scope.dart';
import '../../core/catalog.dart';
import '../../core/repository.dart';
import '../../core/ui.dart';

List<Record> editorialRecords(Json result, String kind) {
  if (result['version'] != 2 || result['entries'] is! List) {
    throw const FormatException('Unsupported catalog response');
  }
  final rows = <String, Record>{};
  final family = kind == 'notices' ? 'notice' : 'current_affairs';
  for (final item in objects(result['entries']).take(180)) {
    final content = object(item['content']);
    final id = item['id'], title = item['title'], source = item['source'];
    final link = source is String ? Uri.tryParse(source) : null;
    final body = content['body'], revision = item['revision'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 100 ||
        item['family'] != family ||
        item['state'] != 'Published' ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 180 ||
        body is! String ||
        body.trim().isEmpty ||
        body.length > 24000 ||
        revision is! int ||
        revision < 1 ||
        link?.scheme != 'https' ||
        link?.host.isEmpty != false ||
        link!.userInfo.isNotEmpty)
      continue;
    if ((rows[id]?.data['revision'] as int? ?? 0) >= revision) continue;
    rows[id] = Record(kind, id, {
      'title': title,
      'body': body,
      'source': link.toString(),
      'revision': revision,
      'date': item['publishAt'] ?? item['at'],
      'events': [
        for (final event in objects(content['events']).take(25))
          if (event['title'] is String && civilDate(event['date']) != null)
            event,
      ],
    });
  }
  return rows.values.toList();
}

class EditorialPage extends StatefulWidget {
  const EditorialPage({super.key, this.notices = false});
  final bool notices;
  @override
  State<EditorialPage> createState() => _EditorialState();
}

class _EditorialState extends State<EditorialPage> {
  bool fetching = false;
  String get kind => widget.notices ? 'notices' : 'briefs';
  String get title =>
      widget.notices ? 'Published recruitment notices' : 'Current affairs';

  Future<void> refresh() async {
    final app = VardiScope.read(context);
    if (fetching || !app.api.configured) return;
    setState(() => fetching = true);
    try {
      final result = await app.api.get(
        '/v2/catalog?family=${widget.notices ? 'notice' : 'current_affairs'}',
      );
      final rows = editorialRecords(result, kind)
          .where(
            (r) =>
                (app.data(kind, r.id)['revision'] as int? ?? 0) <=
                (r.data['revision'] as int),
          )
          .toList();
      if (rows.isEmpty) {
        if (mounted) message(context, 'No new reviewed content is available.');
        return;
      }
      await app.change(
        write: [
          ...rows,
          Record('contentSync', kind, {'at': app.clock().toIso8601String()}),
        ],
      );
      if (mounted) message(context, 'Offline content updated');
    } catch (_) {
      if (mounted)
        message(
          context,
          'Could not refresh. Your downloaded content is still available.',
        );
    } finally {
      if (mounted) setState(() => fetching = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final app = VardiScope.of(c);
    final rows = app.records(kind);
    final updated = time(app.data('contentSync', kind)['at']);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(c, title)),
        actions: [
          if (app.api.configured)
            IconButton(
              tooltip: tr(c, 'Refresh'),
              onPressed: fetching ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: PageBody(
        children: [
          PageTitle(
            title,
            widget.notices
                ? 'Open source notices and save dates to your calendar.'
                : 'Read editor-reviewed briefs with their original sources.',
          ),
          if (updated != null)
            Text(
              tr(c, 'Last downloaded {date}', {'date': shortDate(c, updated)}),
            ),
          if (fetching) const LinearProgressIndicator(),
          if (rows.isEmpty)
            Panel(
              child: Text(tr(c, 'No reviewed content has been downloaded.')),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                child: ExpansionTile(
                  title: Text(r.data['title'] as String),
                  subtitle: time(r.data['date']) == null
                      ? null
                      : Text(shortDate(c, time(r.data['date'])!)),
                  childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  tilePadding: EdgeInsets.zero,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(r.data['body'] as String),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          await app.device.browse(r.data['source'] as String);
                        } catch (_) {
                          if (c.mounted) message(c, 'Could not open this link');
                        }
                      },
                      icon: const Icon(Icons.open_in_new),
                      label: Text(tr(c, 'Open source')),
                    ),
                    if (widget.notices)
                      for (final event in objects(r.data['events']))
                        if (event['title'] is String &&
                            time(event['date']) != null)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(event['title'] as String),
                            subtitle: Text(shortDate(c, time(event['date'])!)),
                            trailing: IconButton(
                              tooltip: tr(c, 'Save date'),
                              icon: const Icon(Icons.calendar_today),
                              onPressed: () async {
                                final date = dayKey(time(event['date'])!);
                                await app.store(
                                  'calendar',
                                  'notice:${r.id}:$date:${event['title']}',
                                  {
                                    'title': event['title'],
                                    'date': date,
                                    'source': 'From my notice',
                                    'reference': r.data['source'],
                                  },
                                );
                                if (c.mounted) message(c, 'Date saved');
                              },
                            ),
                          ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

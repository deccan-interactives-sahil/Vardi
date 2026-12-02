import 'dart:convert';
import 'dart:typed_data';
import "dart:ui" show Locale;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:vardi/app/model.dart';
import 'package:vardi/core/catalog.dart';
import 'package:vardi/core/commerce.dart';
import 'package:vardi/core/platform.dart';
import 'package:vardi/core/repository.dart';
import 'package:vardi/core/ui.dart';
import 'package:vardi/features/preparation/editorial_page.dart';
import 'package:vardi/features/preparation/exams.dart';
import 'package:vardi/features/running/track.dart';

final date = DateTime.utc(2026, 11, 30, 8);

class _Verifier extends VardiApi {
  @override
  Future<Json> post(String path, Json data) async => {
    'product': data['product'],
    'purchased': true,
  };
}

PurchaseDetails receipt(String sku) => PurchaseDetails(
  productID: sku,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: 'testing-only',
    source: 'google_play',
  ),
  transactionDate: null,
  status: PurchaseStatus.purchased,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async => catalog = await Catalog.load());

  test(
    'UP eligibility resolves post, sex, category and inclusive birth dates',
    () {
      final si = const Candidate(
        track: 'up',
        post: '',
        option: 'si',
        category: 'General',
        education: 'grad_any',
      );
      expect(catalog.preliminary(si)['Age'], isNull);
      expect(catalog.preliminary(si)['Education'], isTrue);
      expect(
        catalog.preliminary(si.update({'education': '12th_any'}))['Education'],
        isFalse,
      );
      for (final (birth, passed) in [
        ('1994-07-01', false),
        ('1994-07-02', true),
        ('2004-07-01', true),
        ('2004-07-02', false),
      ]) {
        expect(
          catalog.preliminary(si.update({'birthDate': birth}))['Age'],
          passed,
        );
      }
      final sc = si.update({'category': 'SC', 'birthDate': '1989-07-02'});
      expect(catalog.preliminary(sc)['Age'], isTrue);
      expect(
        catalog.preliminary(sc.update({'category': 'Sports'}))['Age'],
        isNull,
      );
      final example = si.update({
        'option': 'constable',
        'birthDate': '1999-04-06',
      });
      expect(catalog.preliminary(example)['Age'], isFalse);
      expect(catalog.preliminary(example.update({'sex': 'F'}))['Age'], isTrue);
      expect(civilDate('2004-02-30'), isNull);
      expect(sc.toJson()['birthDate'], '1989-07-02');
    },
  );

  test(
    'exam snapshots are immutable and expiry caps scoring and question time',
    () {
      final questions = dailyQuestions(catalog, 'army', date, sample: true);
      final e = ExamClock(
        'expiry',
        'Practice',
        questions,
        date,
        1,
        marking: {'right': 3, 'wrong': 1},
        lastViewed: date,
      );
      e.answers[questions[0].id] = questions[0].answer;
      e.flags.add(questions[1].id);
      e.jump(1, date.add(const Duration(seconds: 35)));
      final draft = e.toJson();
      e.answers[questions[1].id] = (questions[1].answer + 1) % 4;
      final restored = ExamClock.restore(draft);
      expect(restored.answers, hasLength(1));
      expect(restored.cursor, 1);
      expect(restored.flags, contains(questions[1].id));
      expect(restored.observedAt, date.add(const Duration(seconds: 35)));
      expect(restored.marking['wrong'], 1);
      final result = e.score(3, 1, date.add(const Duration(minutes: 2)));
      expect(result['marks'], 2);
      expect(result['unanswered'], 1);
      expect(result['duration'], 60);
      expect(
        result['at'],
        date.add(const Duration(minutes: 1)).toIso8601String(),
      );
      expect(e.timings.values.fold(0, (total, time) => total + time), 60);
      expect(
        objects(
          object(result['subjects']).values.toList(),
        ).fold<num>(0, (n, row) => n + (row['marks'] as num)),
        2,
      );
    },
  );

  test('published question and notice payloads reject malformed rows', () {
    final question = dailyQuestions(
      catalog,
      'army',
      date,
      sample: true,
    ).first.data;
    final set = {
      'id': 'set',
      'title': 'Practice',
      'date': '2026-11-30',
      'status': 'Published',
      'questions': [question],
    };
    expect(
      publishedSets({
        'version': 1,
        'questionSets': [set],
      }),
      hasLength(1),
    );
    expect(
      publishedSets({
        'version': 1,
        'questionSets': [
          {
            ...set,
            'questions': [question, question],
          },
          {...set, 'date': '2026-11-31'},
        ],
      }),
      isEmpty,
    );
    final notice = {
      'id': 'one',
      'revision': 2,
      'family': 'notice',
      'state': 'Published',
      'title': 'Notice',
      'source': 'https://example.invalid',
      'content': {'body': 'Reviewed details'},
    };
    final entries = [
      notice,
      {...notice, 'revision': 1},
      {...notice, 'id': 'draft', 'state': 'Draft'},
      {...notice, 'id': 'bad', 'source': 1},
    ];
    expect(
      editorialRecords({
        'version': 2,
        'entries': entries,
      }, 'notices').single.data['revision'],
      2,
    );
    expect(
      () => editorialRecords({'entries': entries}, 'notices'),
      throwsFormatException,
    );
  });

  test(
    'monotonic GPS rejects old native fixes and survives a rolled-back wall clock',
    () {
      final start = date.millisecondsSinceEpoch;
      final r = RunSession(
        '1',
        date,
        'Easy',
        1600,
        0,
        RunTrack(splitLength: 400),
      );
      r.resume(date);
      Json fix(int ms, double longitude, int clock) => {
        't': start + ms,
        'clock': start + clock,
        'la': 19.0,
        'lo': longitude,
        'a': 3.0,
        'speed': 3.0,
      };
      final oldWall = date.subtract(const Duration(hours: 2));
      expect(r.ingest(fix(1000, 72.0, 18000), oldWall), isFalse);
      expect(r.ingest(fix(2000, 72.0, 2100), oldWall), isTrue);
      expect(r.ingest(fix(5000, 72.00009, 5050), oldWall), isTrue);
      expect(r.track.metres, greaterThan(8));
      expect(r.ingest(fix(5000, 72.00009, 5050), oldWall), isFalse);
    },
  );

  test(
    'route import fills a missing route once and preserves an existing path',
    () async {
      final store = MemoryRepository();
      final app = AppModel(catalog, store, clock: () => date);
      await app.load();
      Uint8List backup(double longitude) => Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'vardi-flutter',
            'version': 1,
            'records': [
              {
                'kind': 'run',
                'id': 'r',
                'data': {
                  'at': date.toIso8601String(),
                  'seconds': 300,
                  'metres': 1000,
                  'points': [
                    {'lo': longitude},
                  ],
                },
              },
              {
                'kind': 'route',
                'id': 'r',
                'data': {
                  'points': [
                    {'la': 19, 'lo': longitude},
                  ],
                },
              },
            ],
          }),
        ),
      );
      expect(await app.import(backup(72), changeProfile: false), 2);
      expect(await app.import(backup(73), changeProfile: false), 0);
      expect(
        objects((await store.get('route', 'r'))!.data['points']).single['lo'],
        72,
      );
      expect(
        utf8.decode(await app.export(coordinates: false)),
        isNot(contains('"lo"')),
      );
    },
  );

  test(
    'billing activates only after durable storage and serialises distinct grants',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final billing = VardiBilling(_Verifier(), Device());
      var fail = true;
      Json saved = {};
      messenger.setMockMethodCallHandler(Device.channel, (call) async {
        if (fail) throw PlatformException(code: 'storage');
        saved = object(jsonDecode(call.arguments as String));
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(Device.channel, null);
        billing.dispose();
      });
      await billing.update(receipt(VardiBilling.force('army')));
      expect(billing.hasPass('army'), isFalse);
      fail = false;
      await Future.wait([
        billing.update(receipt(VardiBilling.force('army'))),
        billing.update(receipt(VardiBilling.force('navy'))),
      ]);
      expect(saved.keys, containsAll(['vardi_force_army', 'vardi_force_navy']));
      expect(billing.hasPass('army'), isTrue);
    },
  );

  test(
    'English, Hindi and Marathi translation keys and substitutions match',
    () async {
      final keys = <String, Set<String>>{};
      final substitutions = RegExp(r'\{[a-zA-Z]+\}');
      for (final locale in ['en', 'hi', 'mr']) {
        final data = object(
          jsonDecode(
            await rootBundle.loadString('assets/l10n/app_$locale.arb'),
          ),
        );
        keys[locale] = data.keys.where((key) => !key.startsWith('@')).toSet();
        for (final key in keys[locale]!) {
          expect(
            substitutions
                .allMatches(data[key] as String)
                .map((m) => m.group(0))
                .toList()
              ..sort(),
            substitutions.allMatches(key).map((m) => m.group(0)).toList()
              ..sort(),
            reason: '$locale: $key',
          );
        }
      }
      expect(keys['hi'], keys['en']);
      expect(keys['mr'], keys['en']);
      expect(const CopyDelegate().isSupported(const Locale('ur')), isFalse);
    },
  );
}

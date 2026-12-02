import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:vardi/app/model.dart';
import 'package:vardi/core/catalog.dart';
import 'package:vardi/core/commerce.dart';
import 'package:vardi/core/platform.dart';
import 'package:vardi/core/repository.dart';
import 'package:vardi/features/preparation/exams.dart';
import 'package:vardi/features/profile/migration.dart';
import 'package:vardi/features/running/track.dart';
import 'package:vardi/features/training/training.dart';

final today = DateTime.utc(2026, 11, 30);

class _PlayVerifier extends VardiApi {
  String? purchasedToken;
  @override
  Future<Json> post(String path, Json data) async => {
    'product': data['product'],
    'purchased': data['purchaseToken'] == purchasedToken,
  };
}

PurchaseDetails event(String token) => PurchaseDetails(
  productID: 'vardi_force_army',
  transactionDate: null,
  status: PurchaseStatus.purchased,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: token,
    source: 'google_play',
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async => catalog = await Catalog.load());

  test(
    'canonical subjects keep legacy IDs and filters select only matching multilingual questions',
    () {
      final bank = validQuestions(
        catalog.questions('mahapolice'),
        distinctPrompts: true,
      );
      expect(
        bank
            .where((q) => q.data['subj'] == 'Maths')
            .every((q) => q.subjectId == 'mathematics'),
        isTrue,
      );
      expect(bank.any((q) => q.id.startsWith('police-bank-')), isTrue);
      final selected = filterPractice(
        bank,
        subject: 'mathematics',
        topic: 'percentages',
        language: 'mr',
        difficulty: 'standard',
      );
      final q = selected.single;
      expect(q.id, 'v202-successive-change');
      expect(q.localizedText('mr'), contains('किंमत'));
      expect(q.localizedOptions('mr')[q.answer], '₹480');
      expect(q.explanation('hi'), contains('₹480'));
      expect(q.appliesTo('navy', 'police'), isFalse);
      expect(
        Question.valid({...q.data, 'subjectId': 'history_invalid'}),
        isFalse,
      );
      expect(
        Question.valid({
          ...q.data,
          'translations': {
            'mr': {'q': 'Missing choices'},
          },
        }),
        isFalse,
      );
      expect(
        validQuestions([
          q.data,
          {...q.data, 'id': 'other', 'q': '${q.text} !!'},
        ], distinctPrompts: true),
        hasLength(1),
      );
      expect(
        validQuestions([
          q.data,
          {...q.data, 'id': 'old-attempt-reference'},
        ]),
        hasLength(2),
      );
    },
  );

  test(
    'SSC GD and AFCAT use inclusive notice windows and distinct eligibility facts',
    () {
      final gd = const Candidate(
        track: 'ssc_gd',
        education: '10th',
        category: 'OBC',
      ).update({'birthDate': '2000-01-02'});
      expect(catalog.preliminary(gd)['Education'], isNull);
      expect(
        catalog.preliminary(
          gd.update({'educationDate': '2026-01-01'}),
        )['Education'],
        isTrue,
      );
      expect(
        catalog.preliminary(
          gd.update({'educationDate': '2026-01-02'}),
        )['Education'],
        isFalse,
      );
      expect(catalog.preliminary(gd)['Age'], isTrue);
      expect(
        catalog.preliminary(gd.update({'birthDate': '2000-01-01'}))['Age'],
        isFalse,
      );
      expect(
        catalog.preliminary(gd.update({'category': 'NCC'}))['Age'],
        isNull,
      );
      final flying = const Candidate(
        track: 'afcat',
        post: 'flying',
      ).update({'birthDate': '2002-07-02'});
      expect(catalog.preliminary(flying)['Age'], isNull);
      expect(
        catalog.preliminary(flying.update({'pilotLicence': false}))['Age'],
        isFalse,
      );
      expect(
        catalog.preliminary(flying.update({'pilotLicence': true}))['Age'],
        isTrue,
      );
      expect(
        catalog.preliminary(flying.update({'post': 'gd_tech'}))['Age'],
        isTrue,
      );
    },
  );

  test('source labels recognise previous human-readable check dates', () {
    final rules = catalog.rules(const Candidate(track: 'mahapolice'));
    expect(rules.source['checked'], '29 November 2026');
    expect(rules.verificationLabel, 'Primary source checked');
    final unchecked = TrackRules(rules.track, rules.post, {
      ...rules.variant,
      'source': {...rules.source, 'checked': null},
    });
    expect(unchecked.verificationLabel, 'Provisional reference');
  });

  test(
    'scoring rejects invalid measurements and unsupported or broken thresholds',
    () {
      final army = catalog.rules(const Candidate());
      expect(army.run.score(330), 60);
      expect(army.run.score(330.01), 48);
      expect(army.run.score(-20), isNull);
      expect(army.run.passed(double.infinity), isNull);
      final malformed = EventRule({
        ...army.run.data,
        'marks': [
          [330, 60],
          [300, 30],
        ],
      });
      expect(malformed.score(320), isNull);
      final events = catalog
          .rules(const Candidate(track: 'mahapolice', sex: 'F'))
          .events;
      expect(events.map((e) => e.manualMax).toList(), [20, 15, 15]);
      expect(events.first.metres, 800);
      expect(events.first.validManualMarks(0), isTrue);
      expect(events.first.validManualMarks(21), isFalse);
      expect(events.last.score(5), isNull);
    },
  );

  test('verified SSC GD scores only a full correctly distributed paper', () {
    final q = validQuestions(catalog.questions('ssc_gd')).first;
    final paper = [
      for (final section in sscGd2026.sections.keys)
        for (var i = 0; i < 20; i++)
          Question({
            ...q.data,
            'id': '$section-$i',
            'subjectId': section == 'language' ? 'hindi' : section,
          }),
    ];
    expect(sscGd2026.matches(paper), isTrue);
    expect(sscGd2026.matches(paper.take(79).toList()), isFalse);
    expect(sscGd2026.matches([...paper.take(79), paper.first]), isFalse);
    expect(sscGd2026.marking['wrong'], .25);
    expect(practiceMarking['wrong'], 0);
  });

  test(
    'spaced revision delays early retries, increases intervals and resets after a mistake',
    () {
      final q = validQuestions(catalog.questions('mahapolice')).first;
      Json attempt(int day, bool correct) => {
        'at': today.add(Duration(days: day)).toIso8601String(),
        'questions': [q.data],
        'answers': {q.id: correct ? q.answer : (q.answer + 1) % 4},
      };
      final first = revisionQueue([attempt(0, false), attempt(0, true)])[q.id]!;
      expect(first.due, today.add(const Duration(days: 1)));
      final next = revisionQueue([attempt(0, false), attempt(1, true)])[q.id]!;
      expect(next.due, today.add(const Duration(days: 4)));
      final failed = revisionQueue([
        attempt(0, false),
        attempt(1, true),
        attempt(4, false),
      ])[q.id]!;
      expect(failed.streak, 0);
      expect(failed.due, today.add(const Duration(days: 5)));
    },
  );

  test(
    'run resume tolerates a backward clock change without connecting paused segments',
    () {
      final r = RunSession(
        '8',
        today,
        'Easy',
        1600,
        0,
        RunTrack(splitLength: 400),
      );
      bool fix(DateTime t, double lo) => r.ingest({
        't': t.millisecondsSinceEpoch,
        'clock': t.millisecondsSinceEpoch,
        'la': 19,
        'lo': lo,
        'a': 3,
        'speed': 3,
      }, t);
      r.resume(today);
      expect(fix(today.add(const Duration(seconds: 1)), 72), isTrue);
      expect(fix(today.add(const Duration(seconds: 4)), 72.0001), isTrue);
      final before = r.track.metres;
      r.pause(today.add(const Duration(seconds: 5)));
      final back = today.subtract(const Duration(hours: 1));
      r.resume(back);
      expect(fix(back.add(const Duration(seconds: 1)), 72.1), isTrue);
      expect(r.track.metres, before);
      expect(r.track.points.last['gap'], isTrue);
      expect(r.elapsed(back.add(const Duration(seconds: 1))), 6);
    },
  );

  test(
    'backup preview rejects unsafe rows and repeat restore preserves settings and the first record',
    () async {
      final app = AppModel(catalog, MemoryRepository(), clock: () => today);
      await app.load();
      final raw = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'vardi-flutter',
            'version': 1,
            'records': [
              {
                'kind': 'exam',
                'id': 'broken',
                'data': {'at': today.toIso8601String(), 'label': 9},
              },
              {
                'kind': 'meta',
                'id': 'candidate',
                'data': {'track': 'army', 'days': 'four'},
              },
              {
                'kind': 'meta',
                'id': 'language',
                'data': {'value': 'mr'},
              },
              {
                'kind': 'meta',
                'id': 'language',
                'data': {'value': 'hi'},
              },
              {
                'kind': 'meta',
                'id': 'trial',
                'data': {'end': '2099-01-01'},
              },
            ],
          }),
        ),
      );
      final preview = inspectBackup(raw, catalog);
      expect(preview.invalid, 3);
      expect(preview.duplicates, 1);
      expect(await app.importPreview(preview, changeProfile: true), 1);
      expect(app.locale, 'mr');
      expect(await app.importPreview(preview, changeProfile: true), 0);
      expect(app.trialEnd, isNull);
      expect(
        inspectBackup(await app.export(coordinates: false), catalog).counts,
        {'meta': 1},
      );
    },
  );

  test(
    'unrelated invalid Play tokens leave existing verified grants intact',
    () async {
      final api = _PlayVerifier()..purchasedToken = 'verified-one';
      final billing = VardiBilling(api, Device());
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var encryptedPayload = '';
      messenger.setMockMethodCallHandler(Device.channel, (call) async {
        if (call.method == 'secureGrants') return encryptedPayload;
        encryptedPayload = call.arguments as String;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(Device.channel, null);
        billing.dispose();
      });
      await billing.update(event('verified-one'));
      expect(billing.hasPass('army'), isTrue);
      expect(encryptedPayload, isNot(contains('verified-one')));
      final reopened = VardiBilling(api, Device());
      addTearDown(reopened.dispose);
      await reopened.load();
      await reopened.update(event('unrelated'));
      expect(reopened.hasPass('army'), isTrue);
      api.purchasedToken = null;
      await reopened.update(event('verified-one'));
      expect(reopened.hasPass('army'), isFalse);
    },
  );

  test(
    'missed-session move preserves schedule size and does not propose catch-up during recovery',
    () async {
      var now = today;
      final app = AppModel(catalog, MemoryRepository(), clock: () => now);
      await app.load();
      await app.saveCandidate(const Candidate(track: 'mahapolice', days: 3));
      final missed = app.plan.first;
      final before = app.plan.where((s) => !s.rest).length;
      now = today.add(const Duration(days: 1));
      expect(app.missedMove?.$1.id, missed.id);
      expect(
        missedSessionMove(
          app.plan,
          app.today,
          app.done,
          recoveryRequired: true,
        ),
        isNull,
      );
      expect(await app.rescheduleMissed(missed.id), isTrue);
      expect(app.todaySession?.id, missed.id);
      expect(app.plan.where((s) => !s.rest).length, before);
      expect(await app.rescheduleMissed(missed.id), isFalse);
      expect(app.records('plan'), hasLength(2));
    },
  );
}

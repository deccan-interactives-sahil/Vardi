import 'dart:math' as math;
import '../../core/catalog.dart';
import 'taxonomy.dart';

class Question {
  Question(this.data);
  final Json data;
  String get id => data['id'] as String;
  String get text => data['q'] as String;
  String get subjectId =>
      data['subjectId'] as String? ?? canonicalSubject(data['subj'] as String);
  String get subject => subjectLabels[subjectId] ?? data['subj'] as String;
  String get topicId {
    final declared = data['topicId'] as String?;
    if (declared != null) return declared;
    final legacy = stableTopic(data['topic'] as String? ?? '');
    return legacy.isNotEmpty ? legacy : '${subjectId}_general';
  }

  String get topic => data['topic'] as String? ?? subject;
  String get difficulty => data['difficulty'] as String? ?? 'mixed';
  String get language => data['language'] as String? ?? 'en';
  bool hasLanguage(String lang) =>
      lang == language || object(data['translations'])[lang] is Map;
  bool appliesTo(String track, String pack) => data['tracks'] is List
      ? (data['tracks'] as List).contains(track)
      : data['pack'] == pack;
  Json translation(String lang) => object(object(data['translations'])[lang]);
  String localizedText(String lang) =>
      translation(lang)['q'] as String? ?? text;
  List<String> localizedOptions(String lang) =>
      (translation(lang)['opts'] as List?)?.cast<String>() ?? options;
  List<String> get options => (data['opts'] as List).cast<String>();
  int get answer => data['ans'] as int;
  String explanation(String lang) {
    final localized =
        translation(lang)['exp'] ??
        data[lang == 'hi'
            ? 'expHi'
            : lang == 'mr'
            ? 'expMr'
            : 'exp'];
    return localized is String && localized.trim().isNotEmpty
        ? localized
        : data['exp'] as String;
  }

  static bool valid(Json q) =>
      q['id'] is String &&
      (q['id'] as String).trim().isNotEmpty &&
      q['q'] is String &&
      (q['q'] as String).trim().isNotEmpty &&
      q['subj'] is String &&
      (q['subj'] as String).trim().isNotEmpty &&
      q['exp'] is String &&
      (q['exp'] as String).trim().isNotEmpty &&
      (q['topic'] == null || q['topic'] is String) &&
      (q['difficulty'] == null ||
          const [
            'mixed',
            'easy',
            'standard',
            'hard',
          ].contains(q['difficulty'])) &&
      (q['language'] == null ||
          const ['en', 'hi', 'mr'].contains(q['language'])) &&
      q['opts'] is List &&
      (q['opts'] as List).length == 4 &&
      (q['opts'] as List).every((i) => i is String && i.trim().isNotEmpty) &&
      (q['opts'] as List)
              .map((i) => (i as String).trim().toLowerCase())
              .toSet()
              .length ==
          4 &&
      q['ans'] is int &&
      (q['ans'] as int) >= 0 &&
      (q['ans'] as int) < 4 &&
      validQuestionMetadata(q);
}

List<Question> validQuestions(Object? data, {bool distinctPrompts = false}) {
  final ids = <String>{};
  final prompts = <String>{};
  return [
    for (final q in objects(data))
      if (Question.valid(q) &&
          ids.add(q['id'] as String) &&
          (!distinctPrompts ||
              prompts.add(questionFingerprint(q['q'] as String))))
        Question(q),
  ];
}

List<Json> publishedSets(Json response) {
  if (response['version'] != 1 || response['questionSets'] is! List) {
    throw const FormatException('Unsupported practice catalog');
  }
  final sets = <String, Json>{};
  for (final set in objects(response['questionSets']).take(30)) {
    final id = set['id'], title = set['title'], raw = set['questions'];
    final questions = validQuestions(raw, distinctPrompts: true);
    if (id is! String ||
        id.isEmpty ||
        id.length > 100 ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 180 ||
        civilDate(set['date']) == null ||
        raw is! List ||
        raw.isEmpty ||
        raw.length > 120 ||
        raw.length != questions.length ||
        !const ['Published', 'Archived'].contains(set['status']))
      continue;
    sets[id] = {
      'id': id,
      'title': title,
      'date': set['date'],
      'status': set['status'],
      if (contentId(set['patternId'])) 'patternId': set['patternId'],
      if (set['revision'] is int) 'revision': set['revision'],
      if (set['source'] is String) 'source': set['source'],
      'questions': questions.map((q) => q.data).toList(),
      if (set['durationMinutes'] is int)
        'durationMinutes': (set['durationMinutes'] as int).clamp(1, 180),
    };
  }
  return sets.values.toList();
}

List<Question> dailyQuestions(
  Catalog c,
  String track,
  DateTime date, {
  bool sample = false,
  String? language,
}) {
  final bank = validQuestions(
    c.questions(track, sample: sample),
    distinctPrompts: true,
  );
  final matching = language == null
      ? bank
      : bank.where((q) => q.hasLanguage(language)).toList();
  final rows = matching.isEmpty ? bank : matching;
  final n =
      indiaDay(date).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  if (sample) return rows.take(3).toList();
  if (rows.isEmpty) return [];
  final take = math.min(6, rows.length);
  return [for (var i = 0; i < take; i++) rows[(n * 6 + i) % rows.length]];
}

class ExamClock {
  ExamClock(
    this.id,
    this.label,
    this.questions,
    this.start,
    this.minutes, {
    this.track = '',
    this.language,
    this.attemptType = 'practice',
    this.sampleId,
    this.cursor = 0,
    Map<String, int>? answers,
    Set<String>? flags,
    Map<String, int>? timings,
    this.lastViewed,
    this.observedAt,
    this.marking = const {},
  }) : answers = answers ?? {},
       flags = flags ?? {},
       timings = timings ?? {};
  final String id, label, track;
  final String? language;
  final String? attemptType, sampleId;
  final List<Question> questions;
  final DateTime start;
  final int minutes;
  int cursor;
  DateTime? lastViewed;
  DateTime? observedAt;
  final Json marking;
  final Map<String, int> answers, timings;
  final Set<String> flags;
  final Set<String> timedOut = {};
  DateTime get deadline => start.add(Duration(minutes: minutes));
  DateTime bounded(DateTime now) => now.isAfter(deadline) ? deadline : now;
  int remaining(DateTime now) =>
      math.max(0, minutes * 60 - math.max(0, now.difference(start).inSeconds));
  Question get active => questions[cursor];
  void touch(DateTime now) {
    now = bounded(now);
    if (lastViewed != null && now.isBefore(lastViewed!)) return;
    final elapsed = lastViewed == null
        ? 0
        : math.max(0, now.difference(lastViewed!).inSeconds);
    if (elapsed > 0)
      timings.update(active.id, (n) => n + elapsed, ifAbsent: () => elapsed);
    // Retain sub-second time until it can be recorded or the user navigates.
    if (elapsed > 0 || lastViewed == null) {
      lastViewed = lastViewed == null
          ? now
          : lastViewed!.add(Duration(seconds: elapsed));
    }
    if (observedAt == null || now.isAfter(observedAt!)) observedAt = now;
  }

  void jump(int index, DateTime now) {
    touch(now);
    cursor = index.clamp(0, questions.length - 1);
    lastViewed = bounded(now);
  }

  Json score(double right, double wrong, DateTime end) {
    end = bounded(end);
    touch(end);
    var correct = 0, incorrect = 0;
    final bySubject = <String, Json>{};
    for (final q in questions) {
      final counts = bySubject.putIfAbsent(
        q.subjectId,
        () => {'right': 0, 'wrong': 0, 'total': 0, 'marks': 0.0},
      );
      counts['total'] = (counts['total'] as int) + 1;
      if (answers[q.id] == null) continue;
      final isRight = answers[q.id] == q.answer;
      if (isRight) {
        correct++;
      } else {
        incorrect++;
      }
      final k = isRight ? 'right' : 'wrong';
      counts[k] = (counts[k] as int) + 1;
      counts['marks'] = (counts['marks'] as num) + (isRight ? right : -wrong);
    }
    return {
      ...toJson(),
      'at': end.toIso8601String(),
      'right': correct,
      'wrong': incorrect,
      'unanswered': questions.length - correct - incorrect,
      'total': questions.length,
      'marks': correct * right - incorrect * wrong,
      'maximum': questions.length * right,
      'subjects': bySubject,
      'duration': math.min(
        minutes * 60,
        math.max(0, end.difference(start).inSeconds),
      ),
    };
  }

  Json toJson() => {
    'id': id,
    'label': label,
    'track': track,
    'language': language,
    'attemptType': attemptType,
    'sampleId': sampleId,
    'start': start.toIso8601String(),
    'questions': questions.map((q) => q.data).toList(),
    'minutes': minutes,
    'cursor': cursor,
    'answers': {...answers},
    'flags': flags.toList(),
    'timings': {...timings},
    'observedAt': observedAt?.toIso8601String(),
    'marking': {...marking},
  };
  factory ExamClock.restore(Json data) {
    final questions = validQuestions(data['questions']);
    if (questions.isEmpty) throw const FormatException('No valid questions');
    final allowed = questions.map((q) => q.id).toSet();
    final answers = object(data['answers']);
    return ExamClock(
      data['id'] as String,
      data['label'] as String,
      questions,
      DateTime.parse(data['start'] as String),
      (data['minutes'] as int).clamp(1, 180),
      track: data['track'] as String? ?? '',
      language: data['language'] as String?,
      attemptType: data['attemptType'] as String?,
      sampleId: data['sampleId'] as String?,
      observedAt: time(data['observedAt']),
      marking: object(data['marking']),
      cursor: (data['cursor'] as int).clamp(0, questions.length - 1),
      answers: {
        for (final e in answers.entries)
          if (allowed.contains(e.key) &&
              e.value is int &&
              e.value >= 0 &&
              e.value < 4)
            e.key: e.value as int,
      },
      flags: (data['flags'] as List? ?? [])
          .whereType<String>()
          .where(allowed.contains)
          .toSet(),
      timings: {
        for (final e in object(data['timings']).entries)
          if (allowed.contains(e.key) && e.value is int && e.value >= 0)
            e.key: e.value as int,
      },
    );
  }
}

List<Question> filterPractice(
  Iterable<Question> bank, {
  String? subject,
  String? topic,
  String? language,
  String? difficulty,
}) => bank
    .where(
      (q) =>
          (subject == null || q.subjectId == subject) &&
          (topic == null || q.topicId == topic) &&
          (language == null || q.hasLanguage(language)) &&
          (difficulty == null || q.difficulty == difficulty),
    )
    .toList();

class RevisionItem {
  const RevisionItem(this.question, this.due, this.streak);
  final Question question;
  final DateTime due;
  final int streak;
}

Map<String, RevisionItem> revisionQueue(Iterable<Json> attempts) {
  final byDate = attempts.where((row) => time(row['at']) != null).toList()
    ..sort((a, b) => time(a['at'])!.compareTo(time(b['at'])!));
  final items = <String, RevisionItem>{};
  for (final row in byDate) {
    final day = indiaDay(time(row['at'])!);
    final answers = object(row['answers']);
    for (final q in validQuestions(row['questions'])) {
      final answer = answers[q.id];
      if (answer is! int || answer < 0 || answer >= q.options.length) continue;
      final old = items[q.id];
      if (answer != q.answer) {
        items[q.id] = RevisionItem(q, day.add(const Duration(days: 1)), 0);
      } else if (old != null && !day.isBefore(old.due)) {
        final streak = (old.streak + 1).clamp(1, 4);
        items[q.id] = RevisionItem(
          q,
          day.add(Duration(days: const [1, 3, 7, 14, 30][streak])),
          streak,
        );
      }
    }
  }
  return items;
}

const practiceMarking = {
  'right': 1.0,
  'wrong': 0.0,
  'title': 'Practice marking',
};

class ExamPattern {
  const ExamPattern({
    required this.id,
    required this.title,
    required this.source,
    required this.minutes,
    required this.right,
    required this.wrong,
    required this.sections,
    this.questionCount,
    this.language,
  });
  final String id, title, source;
  final int minutes;
  final int? questionCount;
  final String? language;
  final double right, wrong;
  final Map<String, int> sections;
  int get size =>
      questionCount ?? sections.values.fold(0, (total, n) => total + n);
  Json get marking => {
    'right': right,
    'wrong': wrong,
    'title': title,
    'source': source,
  };
  bool matches(List<Question> questions) {
    if (questions.length != size ||
        questions.map((q) => q.id).toSet().length != size ||
        language != null && questions.any((q) => !q.hasLanguage(language!)))
      return false;
    final languageSubjects = questions
        .where((q) => q.subjectId == 'english' || q.subjectId == 'hindi')
        .map((q) => q.subjectId)
        .toSet();
    if (sections.containsKey('language') && languageSubjects.length != 1)
      return false;
    final counts = <String, int>{};
    for (final q in questions) {
      final key =
          const ['english', 'hindi'].contains(q.subjectId) &&
              sections.containsKey('language')
          ? 'language'
          : q.subjectId;
      counts.update(key, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts.keys.every(sections.containsKey) &&
        sections.entries.every(
          (e) =>
              e.value > 0 ? counts[e.key] == e.value : (counts[e.key] ?? 0) > 0,
        );
  }
}

const sscGd2026 = ExamPattern(
  id: 'ssc_gd_2026',
  title: 'SSC GD 2026 examination pattern',
  source:
      'https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/Notice_of_CTGD_2026.pdf',
  minutes: 60,
  right: 2,
  wrong: .25,
  sections: {
    'reasoning': 20,
    'general_knowledge': 20,
    'mathematics': 20,
    'language': 20,
  },
);

const afcat2026 = ExamPattern(
  id: 'afcat_02_2026',
  title: 'AFCAT 02/2026 examination pattern',
  source:
      'https://www.careerairforce.gov.in/sites/default/files/inline-files/AFCAT-Cycle-02-2026-Notification.pdf',
  minutes: 120,
  right: 3,
  wrong: 1,
  questionCount: 100,
  language: 'en',
  sections: {
    'general_knowledge': 0,
    'english': 0,
    'mathematics': 0,
    'reasoning': 0,
    'defence': 0,
  },
);

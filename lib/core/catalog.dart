import 'dart:convert';
import 'package:flutter/services.dart';

typedef Json = Map<String, dynamic>;
Json object(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<Json> objects(Object? value) =>
    value is List ? value.whereType<Map>().map(object).toList() : [];
double? number(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;
DateTime? time(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;
DateTime? civilDate(Object? value) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final parsed = DateTime.tryParse(value);
  return parsed != null && dayKey(parsed) == value
      ? DateTime.utc(parsed.year, parsed.month, parsed.day)
      : null;
}

DateTime indiaDay(DateTime now) {
  final ist = now.toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime.utc(ist.year, ist.month, ist.day);
}

String dayKey(DateTime day) => day.toIso8601String().substring(0, 10);

class Candidate {
  const Candidate({
    this.track = 'army',
    this.post = 'gd',
    this.option = '',
    this.name = '',
    this.sex = 'M',
    this.age,
    this.birthDate,
    this.pilotLicence,
    this.height,
    this.weight,
    this.educationDate,
    this.education = '12th_pcm',
    this.marks,
    this.zone = '',
    this.category = '',
    this.experience = 0,
    this.days = 4,
    this.weeks = 12,
    this.minutes = 35,
    this.equipment = false,
    this.supervised = false,
    this.testDate,
    this.start,
    this.revision = '1',
    this.diet = 'veg',
    this.base = const {},
  });
  final String track,
      post,
      option,
      name,
      sex,
      education,
      zone,
      category,
      revision,
      diet;
  final double? age, height, weight, marks;
  final int experience, days, weeks, minutes;
  final bool equipment, supervised;
  final bool? pilotLicence;
  final DateTime? testDate, start, birthDate, educationDate;
  final Map<String, double> base;

  factory Candidate.fromJson(Json json) => Candidate(
    track: json['track'] as String? ?? 'army',
    post: json['post'] as String? ?? 'gd',
    option: json['option'] as String? ?? '',
    name: json['name'] as String? ?? '',
    sex: json['sex'] == 'F' ? 'F' : 'M',
    age: number(json['age']),
    birthDate: civilDate(json['birthDate']),
    pilotLicence: json['pilotLicence'] is bool
        ? json['pilotLicence'] as bool
        : null,
    height: number(json['height']),
    weight: number(json['weight']),
    educationDate: civilDate(json['educationDate']),
    education: json['education'] as String? ?? '12th_pcm',
    marks: number(json['marks']),
    zone: json['zone'] as String? ?? '',
    category: json['category'] as String? ?? '',
    experience: (json['experience'] as int? ?? 0).clamp(0, 2),
    days: (json['days'] as int? ?? 4).clamp(3, 6),
    weeks: (json['weeks'] as int? ?? 12).clamp(4, 26),
    minutes: (json['minutes'] as int? ?? 35).clamp(20, 60),
    equipment: json['equipment'] == true,
    supervised: json['supervised'] == true,
    diet: json['diet'] as String? ?? 'veg',
    revision: json['revision'] as String? ?? '1',
    testDate: time(json['testDate']),
    start: time(json['start']),
    base: {
      for (final e in object(json['base']).entries)
        if (number(e.value) case final double amount when amount >= 0)
          e.key: amount,
    },
  );

  Json toJson() => {
    'track': track,
    'post': post,
    'option': option,
    'name': name,
    'sex': sex,
    'age': age,
    'birthDate': birthDate == null ? null : dayKey(birthDate!),
    'pilotLicence': pilotLicence,
    'height': height,
    'weight': weight,
    'educationDate': educationDate == null ? null : dayKey(educationDate!),
    'education': education,
    'marks': marks,
    'zone': zone,
    'category': category,
    'experience': experience,
    'days': days,
    'weeks': weeks,
    'minutes': minutes,
    'equipment': equipment,
    'supervised': supervised,
    'testDate': testDate?.toIso8601String(),
    'start': start?.toIso8601String(),
    'revision': revision,
    'diet': diet,
    'base': base,
  };
  Candidate update(Json changes) =>
      Candidate.fromJson({...toJson(), ...changes});
}

class EventRule {
  EventRule(this.data);
  final Json data;
  String get id => data['id'] as String;
  String get title => data['title'] as String;
  String get type => data['type'] as String;
  String get unit => data['unit'] as String;
  bool get timed => type == 'sprint' || type == 'run';
  double? get cutoff => number(data['cutoff']);
  double? get conditioning => number(data['conditioning']);
  double? get metres => number(data['metres']);
  int? get manualMax => data['manualMax'] as int?;
  bool validManualMarks(int? value) =>
      value != null && manualMax != null && value >= 0 && value <= manualMax!;
  bool? passed(double? value) =>
      value == null || !valid(value) || cutoff == null
      ? null
      : timed
      ? value <= cutoff!
      : value >= cutoff!;

  int? score(double? value) {
    final rows = data['marks'];
    if (value == null || !valid(value) || rows is! List || rows.isEmpty) {
      return null;
    }
    double? lastBoundary;
    var lastMarks = 1000000;
    int? score;
    for (final row in rows) {
      if (row is! List || row.length != 2) return null;
      final boundary = number(row[0]), marks = row[1];
      if (boundary == null ||
          !valid(boundary) ||
          marks is! int ||
          marks < 0 ||
          marks > lastMarks ||
          lastBoundary != null &&
              (timed ? boundary <= lastBoundary : boundary >= lastBoundary)) {
        return null;
      }
      if (timed ? value <= boundary : value >= boundary) score ??= marks;
      lastBoundary = boundary;
      lastMarks = marks;
    }
    return score ?? 0;
  }

  bool valid(double value) =>
      value.isFinite &&
      switch (type) {
        'run' => value >= 20 && value <= 7200,
        'sprint' => value >= 1 && value <= 120,
        'jump' || 'throw' => value > 0 && value <= 35,
        'check' => value == 1,
        _ => value >= 0 && value <= 300 && value == value.roundToDouble(),
      };
}

class TrackRules {
  TrackRules(this.track, this.post, this.variant);
  final Json track, post, variant;
  Json get source => object(variant['source']);
  List<EventRule> get events =>
      objects(variant['events']).map(EventRule.new).toList();
  EventRule get run => events.firstWhere((e) => e.id == 'run');
  String get key =>
      '${track['id']}/${post['id']}/${variant['sex']}/${variant['option']}';
  String get editionKey => '$key/${source['edition']}';
  String? get note => variant['note'] as String?;
  List<Json> get stages => objects(source['stages']);
  Json get eligibility => object(variant['eligibility']);
  Json get education => eligibility['education'] is Map
      ? object(eligibility['education'])
      : object(post['education']);

  String get verificationLabel => variant['referenceOnly'] == true
      ? 'Reference only'
      : source['checked'] is String &&
            (source['checked'] as String).trim().isNotEmpty
      ? 'Primary source checked'
      : 'Provisional reference';
  (DateTime, DateTime)? birthWindow(String rawCategory, {bool? pilotLicence}) {
    final category =
        eligibility['pilotLicenceRelaxation'] == true && pilotLicence == true
        ? 'commercial_pilot'
        : eligibility['categoryNeutral'] == true
        ? 'general'
        : rawCategory.trim().toLowerCase();
    final row = object(object(eligibility['birthWindows'])[category]);
    final earliest = civilDate(row['from']), latest = civilDate(row['through']);
    return earliest != null && latest != null ? (earliest, latest) : null;
  }
}

class Catalog {
  Catalog(this.data, this.exams);
  final Json data, exams;
  static Future<Catalog> load() async {
    final values = await Future.wait([
      rootBundle.loadString('assets/catalog/recruitment.json'),
      rootBundle.loadString('assets/catalog/questions.json'),
      rootBundle.loadString('assets/catalog/starter-202.json'),
    ]);
    final exams = object(jsonDecode(values[1]));
    final starter = object(jsonDecode(values[2]));
    return Catalog(object(jsonDecode(values[0])), {
      ...exams,
      'bank': [...objects(exams['bank']), ...objects(starter['questions'])],
    });
  }

  List<Json> get tracks => objects(data['tracks']);
  Json? track(String id) =>
      tracks.where((track) => track['id'] == id).firstOrNull;
  Json get education => object(data['education']);
  List<Json> get medical => objects(data['medical']);
  TrackRules rules(Candidate p) {
    final track = this.track(p.track) ?? tracks.first;
    final posts = objects(track['posts']);
    final post =
        posts.where((item) => item['id'] == p.post).firstOrNull ?? posts.first;
    final age = p.age ?? 20;
    final band = p.track == 'delhi'
        ? (age > 40
              ? 45
              : age > 30
              ? 35
              : 20)
        : 20;
    final options = objects(
      post['variants'],
    ).where((v) => v['sex'] == p.sex && v['ageBand'] == band);
    final selected =
        options.where((v) => v['option'] == p.option).firstOrNull ??
        options.first;
    return TrackRules(track, post, selected);
  }

  Map<String, bool?> preliminary(Candidate p) {
    final ruleset = rules(p);
    final post = ruleset.post;
    final age = (post['age'] as List).cast<num>();
    final minHeight = number(object(post['height'])[p.sex]);
    final requirement = ruleset.education;
    final rank = number(object(education[p.education])['rank']);
    final minPct = number(requirement['minPct']) ?? 0;
    final qualifiedBy = civilDate(requirement['qualifiedBy']);
    final birth = p.birthDate;
    final window = ruleset.birthWindow(
      p.category,
      pilotLicence: p.pilotLicence,
    );
    final ageMatch = ruleset.eligibility.containsKey('birthWindows')
        ? window == null || birth == null
              ? null
              : ruleset.eligibility['pilotLicenceRelaxation'] == true &&
                    p.pilotLicence == null &&
                    birth.isBefore(window.$1)
              ? null
              : !birth.isBefore(window.$1) && !birth.isAfter(window.$2)
        : p.age == null ||
              (p.category.isNotEmpty && p.category.toLowerCase() != 'general')
        ? null
        : p.age! >= age[0] && p.age! <= age[1];
    return {
      'Age': ageMatch,
      'Height': p.height == null || minHeight == null
          ? null
          : p.height! >= minHeight,
      'Education':
          requirement['reviewOnly'] == true ||
              qualifiedBy != null && p.educationDate == null ||
              rank == null ||
              (minPct > 0 && p.marks == null)
          ? null
          : (qualifiedBy == null || !p.educationDate!.isAfter(qualifiedBy)) &&
                (p.marks ?? 0) >= minPct &&
                rank >= (number(requirement['minRank']) ?? 0),
    };
  }

  List<Json> documents(Candidate p) {
    final level = number(rules(p).education['minRank']) ?? 1;
    return objects(data['documents'])
        .where(
          (row) => switch (row['reqFor']) {
            'all' => true,
            'minRank2' => level >= 2,
            'minRank4' => level >= 4,
            'cat_reserved' =>
              p.category.isNotEmpty && p.category.toLowerCase() != 'general',
            'dl_exams' =>
              p.sex == 'M' && ['delhi', 'ssc_cpo'].contains(p.track),
            'cat_ncc' =>
              p.category.toLowerCase().contains('ncc') ||
                  p.category.toLowerCase().contains('sports'),
            _ => false,
          },
        )
        .toList();
  }

  String pack(String trackId) =>
      object(exams['packs'])[trackId] as String? ?? 'army';
  Json marking(String trackId) => object(object(exams['marking'])[trackId]);
  List<Json> questions(String trackId, {bool sample = false}) =>
      objects(exams[sample ? 'samples' : 'bank'])
          .where(
            (q) => q['tracks'] is List
                ? (q['tracks'] as List).contains(trackId)
                : q['pack'] == pack(trackId),
          )
          .toList();
}

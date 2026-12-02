import '../../core/catalog.dart';

const subjectLabels = {
  'mathematics': 'Mathematics',
  'science': 'General Science',
  'general_knowledge': 'General Knowledge',
  'reasoning': 'Reasoning',
  'polity': 'Indian Polity',
  'english': 'English',
  'computer': 'Computer basics',
  'defence': 'Defence knowledge',
  'marathi': 'Marathi grammar',
  'hindi': 'Hindi grammar',
  'regional_gk': 'Regional general knowledge',
  'other': 'Other subjects',
};

String canonicalSubject(String label) => switch (label.trim().toLowerCase()) {
  'maths' || 'mathematics' || 'numerical ability' => 'mathematics',
  'science' || 'general science' || 'physics & tech' => 'science',
  'india gk' ||
  'general knowledge' ||
  'general awareness' => 'general_knowledge',
  'reasoning' || 'logical reasoning' => 'reasoning',
  'polity' || 'polity & constitution' || 'indian polity' => 'polity',
  'english' || 'english & verbal' => 'english',
  'computer basics' || 'computer knowledge' => 'computer',
  'defense & aviation gk' ||
  'defense gk' ||
  'internal security & gk' ||
  'defence knowledge' => 'defence',
  'marathi grammar' => 'marathi',
  'hindi grammar' => 'hindi',
  'regional general knowledge' => 'regional_gk',
  _ => 'other',
};

String stableTopic(String label) => label
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

bool contentId(Object? value) =>
    value is String && RegExp(r'^[a-z][a-z0-9_]{0,79}$').hasMatch(value);

bool validQuestionMetadata(Json q) {
  if (q['subjectId'] != null && !subjectLabels.containsKey(q['subjectId'])) {
    return false;
  }
  if (q['topicId'] != null && !contentId(q['topicId']) ||
      q['subtopicId'] != null && !contentId(q['subtopicId']))
    return false;
  if (q['tracks'] != null &&
      (q['tracks'] is! List ||
          (q['tracks'] as List).isEmpty ||
          !(q['tracks'] as List).every(contentId)))
    return false;
  if (q['translations'] != null) {
    if (q['translations'] is! Map) return false;
    for (final entry in object(q['translations']).entries) {
      final loc = object(entry.value), options = loc['opts'];
      if (!const ['en', 'hi', 'mr'].contains(entry.key) ||
          !validCopy(loc['q']) ||
          !validCopy(loc['exp']) ||
          options is! List ||
          options.length != 4 ||
          !options.every(validCopy) ||
          options
                  .map((v) => (v as String).trim().toLowerCase())
                  .toSet()
                  .length !=
              4) {
        return false;
      }
    }
  }
  if (q['revision'] != null &&
      (q['revision'] is! int || (q['revision'] as int) < 1))
    return false;
  if (q['publishedOn'] != null && civilDate(q['publishedOn']) == null) {
    return false;
  }
  if (q['editorial'] != null &&
      q['editorial'] != 'original_practice' &&
      q['editorial'] != 'published')
    return false;
  return q['source'] == null || validCopy(q['source']);
}

bool validCopy(Object? value) => value is String && value.trim().isNotEmpty;

String questionFingerprint(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[\s.,!?;:।]+'), ' ').trim();

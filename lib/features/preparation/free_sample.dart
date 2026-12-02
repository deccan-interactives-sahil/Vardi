import '../../core/catalog.dart';
import 'exams.dart';

const sampleAttempt = 'free_sample';
const sampleCompletion = 'sampleCompletion';

class FreeSample {
  FreeSample(this.questions) : id = _id(questions);
  final List<Question> questions;
  final String id;

  static String _id(List<Question> questions) {
    final ids = questions.map((q) => q.id).toList()..sort();
    return ids.join('.');
  }

  factory FreeSample.forTrack(Catalog catalog, String track) => FreeSample(
    dailyQuestions(catalog, track, DateTime.utc(2000), sample: true),
  );

  static String? fromAttempt(Catalog catalog, Json attempt) {
    final questions = validQuestions(attempt['questions']);
    if (questions.length != 3) return null;
    final id = _id(questions);
    final known = catalog.tracks.any(
      (t) => FreeSample.forTrack(catalog, t['id'] as String).id == id,
    );
    if (!known) return null;
    if (attempt['attemptType'] == sampleAttempt) {
      return attempt['sampleId'] == id ? id : null;
    }
    // Earlier releases saved the English label. Allow existing translated
    // copies only while matching the exact three bundled sample IDs.
    const legacy = {'Free sample', 'मुफ़्त नमूना', 'मोफत नमुना'};
    return attempt['attemptType'] == null && legacy.contains(attempt['label'])
        ? id
        : null;
  }
}

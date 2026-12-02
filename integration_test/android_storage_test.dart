import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:vardi/core/repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('SQLite commits records and removes run and route together', (
    tester,
  ) async {
    final store = await SqlRepository.open();
    await store.apply(
      write: [
        const Record('run', 'integration-check', {
          'metres': 1600,
          'seconds': 420,
        }),
        const Record('route', 'integration-check', {'points': []}),
      ],
    );
    expect((await store.get('run', 'integration-check'))?.data['seconds'], 420);
    expect((await store.list()).any((r) => r.kind == 'route'), isFalse);
    await store.apply(
      delete: [('run', 'integration-check'), ('route', 'integration-check')],
    );
    expect(await store.get('run', 'integration-check'), isNull);
    expect(await store.get('route', 'integration-check'), isNull);
    await store.db.close();
  });
}

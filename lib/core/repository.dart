import 'dart:convert';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'catalog.dart';

class Record {
  const Record(this.kind, this.id, this.data);
  final String kind, id;
  final Json data;
  String get key => '$kind/$id';
}

abstract interface class Repository {
  Future<List<Record>> list({bool routes = false});
  Future<Record?> get(String kind, String id);
  Future<void> apply({
    List<Record> write = const [],
    List<(String, String)> delete = const [],
  });
}

class SqlRepository implements Repository {
  SqlRepository(this.db);
  final Database db;
  static Future<SqlRepository> open() async => SqlRepository(
    await openDatabase(
      path.join(await getDatabasesPath(), 'vardi2.sqlite'),
      version: 2,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE records (kind TEXT NOT NULL, id TEXT NOT NULL, changed INTEGER NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(kind,id))',
        );
        await db.execute(
          'CREATE INDEX records_by_kind ON records(kind, changed DESC)',
        );
      },
      onUpgrade: (db, old, _) async {
        if (old < 2)
          await db.execute(
            'CREATE INDEX IF NOT EXISTS records_by_kind ON records(kind, changed DESC)',
          );
      },
    ),
  );
  Record decode(Map<String, Object?> row) => Record(
    row['kind'] as String,
    row['id'] as String,
    object(jsonDecode(row['payload'] as String)),
  );

  @override
  Future<List<Record>> list({bool routes = false}) async {
    final rows = await db.query(
      'records',
      where: routes ? null : "kind <> 'route'",
      orderBy: 'changed DESC, id DESC',
    );
    return rows.map(decode).toList();
  }

  @override
  Future<Record?> get(String kind, String id) async {
    final rows = await db.query(
      'records',
      where: 'kind=? AND id=?',
      whereArgs: [kind, id],
      limit: 1,
    );
    return rows.isEmpty ? null : decode(rows.first);
  }

  @override
  Future<void> apply({
    List<Record> write = const [],
    List<(String, String)> delete = const [],
  }) => db.transaction((txn) async {
    final batch = txn.batch();
    for (final (kind, id) in delete) {
      batch.delete('records', where: 'kind=? AND id=?', whereArgs: [kind, id]);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final r in write) {
      batch.insert('records', {
        'kind': r.kind,
        'id': r.id,
        'changed': now,
        'payload': jsonEncode(r.data),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  });
}

class MemoryRepository implements Repository {
  final records = <String, Record>{};
  @override
  Future<List<Record>> list({bool routes = false}) async =>
      records.values.where((r) => routes || r.kind != 'route').toList();
  @override
  Future<Record?> get(String kind, String id) async => records['$kind/$id'];
  @override
  Future<void> apply({
    List<Record> write = const [],
    List<(String, String)> delete = const [],
  }) async {
    for (final (kind, id) in delete) {
      records.remove('$kind/$id');
    }
    for (final r in write) {
      records[r.key] = r;
    }
  }
}

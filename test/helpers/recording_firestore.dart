import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';

/// Serializes Dart / Firestore values into exact Firestore REST Value JSON
/// (`integerValue`, `doubleValue`, `stringValue`, `booleanValue`, `nullValue`,
/// `timestampValue`, `mapValue`, `arrayValue`) so the emulator evaluates the
/// exact same runtime types the Flutter SDK writes.
Map<String, dynamic> toFirestoreRestValue(Object? value) {
  if (value == null) return const {'nullValue': null};
  if (value is bool) return {'booleanValue': value};
  if (value is int) return {'integerValue': value.toString()};
  if (value is double) return {'doubleValue': value};
  if (value is String) return {'stringValue': value};
  if (value is Timestamp) {
    return {'timestampValue': value.toDate().toUtc().toIso8601String()};
  }
  if (value is DateTime) {
    return {'timestampValue': value.toUtc().toIso8601String()};
  }
  if (value is List) {
    return {
      'arrayValue': {
        'values': [for (final item in value) toFirestoreRestValue(item)],
      },
    };
  }
  if (value is Map) {
    return {
      'mapValue': {
        'fields': {
          for (final e in value.entries)
            e.key.toString(): toFirestoreRestValue(e.value),
        },
      },
    };
  }
  throw UnsupportedError(
    'Unsupported Firestore value type for REST replay: ${value.runtimeType}',
  );
}

Map<String, dynamic> toFirestoreRestFields(Map<String, dynamic> data) {
  return {for (final e in data.entries) e.key: toFirestoreRestValue(e.value)};
}

class RecordedOp {
  const RecordedOp({
    required this.kind,
    required this.path,
    this.fields,
    this.merge = false,
  });

  /// `'set'` or `'delete'`.
  final String kind;
  final String path;
  final Map<String, dynamic>? fields;
  final bool merge;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'path': path,
    if (fields != null) 'fields': fields,
    if (kind == 'set') 'merge': merge,
  };
}

class RecordedBatch {
  const RecordedBatch({
    required this.index,
    required this.fromWriteBatch,
    required this.ops,
  });

  final int index;
  final bool fromWriteBatch;
  final List<RecordedOp> ops;

  Map<String, dynamic> toJson() => {
    'index': index,
    'fromWriteBatch': fromWriteBatch,
    'opCount': ops.length,
    'ops': [for (final op in ops) op.toJson()],
  };
}

/// Transparent recording proxy around [FakeFirebaseFirestore] that records
/// every single `set` / `delete` and every `WriteBatch.commit()` in exact
/// commit order, preserving exact batch boundaries and Firestore types.
class RecordingFirebaseFirestore implements FirebaseFirestore {
  RecordingFirebaseFirestore(this.inner);

  final FakeFirebaseFirestore inner;
  final List<RecordedBatch> batches = [];
  bool recording = true;

  void clearRecorded() => batches.clear();

  void _recordBatch({
    required bool fromWriteBatch,
    required List<RecordedOp> ops,
  }) {
    if (!recording || ops.isEmpty) return;
    batches.add(
      RecordedBatch(
        index: batches.length,
        fromWriteBatch: fromWriteBatch,
        ops: List.unmodifiable(ops),
      ),
    );
  }

  DocumentReference<Map<String, dynamic>> _unwrapDocRef(
    DocumentReference<Object?> ref,
  ) {
    if (ref is _RecordingDocRef) return ref.inner;
    return ref as DocumentReference<Map<String, dynamic>>;
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _RecordingCollectionRef(this, inner.collection(collectionPath));
  }

  @override
  DocumentReference<Map<String, dynamic>> doc(String documentPath) {
    return _RecordingDocRef(this, inner.doc(documentPath));
  }

  @override
  WriteBatch batch() => _RecordingWriteBatch(this, inner.batch());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _RecordingCollectionRef
    implements CollectionReference<Map<String, dynamic>> {
  _RecordingCollectionRef(this.recorder, this.inner);

  final RecordingFirebaseFirestore recorder;
  final CollectionReference<Map<String, dynamic>> inner;

  @override
  String get id => inner.id;

  @override
  String get path => inner.path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    return _RecordingDocRef(recorder, inner.doc(path));
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      inner.get(options);

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => inner.snapshots(
    includeMetadataChanges: includeMetadataChanges,
    source: source,
  );

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => inner.where(
    field,
    isEqualTo: isEqualTo,
    isNotEqualTo: isNotEqualTo,
    isLessThan: isLessThan,
    isLessThanOrEqualTo: isLessThanOrEqualTo,
    isGreaterThan: isGreaterThan,
    isGreaterThanOrEqualTo: isGreaterThanOrEqualTo,
    arrayContains: arrayContains,
    arrayContainsAny: arrayContainsAny,
    whereIn: whereIn,
    whereNotIn: whereNotIn,
    isNull: isNull,
  );

  @override
  Query<Map<String, dynamic>> orderBy(Object field, {bool descending = false}) =>
      inner.orderBy(field, descending: descending);

  @override
  Query<Map<String, dynamic>> limit(int limit) => inner.limit(limit);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _RecordingDocRef implements DocumentReference<Map<String, dynamic>> {
  _RecordingDocRef(this.recorder, this.inner);

  final RecordingFirebaseFirestore recorder;
  final DocumentReference<Map<String, dynamic>> inner;

  @override
  String get id => inner.id;

  @override
  String get path => inner.path;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _RecordingCollectionRef(recorder, inner.collection(collectionPath));
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      inner.get(options);

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => inner.snapshots(
    includeMetadataChanges: includeMetadataChanges,
    source: source,
  );

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    final merge = options?.merge ?? false;
    recorder._recordBatch(
      fromWriteBatch: false,
      ops: [
        RecordedOp(
          kind: 'set',
          path: inner.path,
          fields: toFirestoreRestFields(data),
          merge: merge,
        ),
      ],
    );
    await inner.set(data, options);
  }

  @override
  Future<void> delete() async {
    recorder._recordBatch(
      fromWriteBatch: false,
      ops: [RecordedOp(kind: 'delete', path: inner.path)],
    );
    await inner.delete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingWriteBatch implements WriteBatch {
  _RecordingWriteBatch(this.recorder, this.inner);

  final RecordingFirebaseFirestore recorder;
  final WriteBatch inner;
  final List<RecordedOp> _ops = [];

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    final rawRef = recorder._unwrapDocRef(document);
    final map = Map<String, dynamic>.from(data as Map);
    final merge = options?.merge ?? false;
    _ops.add(
      RecordedOp(
        kind: 'set',
        path: rawRef.path,
        fields: toFirestoreRestFields(map),
        merge: merge,
      ),
    );
    inner.set(rawRef, map, options);
  }

  @override
  void delete(DocumentReference<Object?> document) {
    final rawRef = recorder._unwrapDocRef(document);
    _ops.add(RecordedOp(kind: 'delete', path: rawRef.path));
    inner.delete(rawRef);
  }

  @override
  Future<void> commit() async {
    recorder._recordBatch(fromWriteBatch: true, ops: _ops);
    await inner.commit();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

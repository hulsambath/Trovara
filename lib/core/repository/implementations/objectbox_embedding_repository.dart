import 'dart:math';
import 'dart:typed_data';

import 'package:trovara/core/repository/base/objectbox_store_manager.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/models/note_embedding.dart';
import 'package:trovara/objectbox.g.dart';

/// ObjectBox implementation of [IEmbeddingRepository].
///
/// Stores [NoteEmbedding] entities in the shared ObjectBox store.
class ObjectBoxEmbeddingRepository implements IEmbeddingRepository {
  late Box<NoteEmbedding> _box;
  bool _isInitialized = false;

  @override
  Future<void> initialize() async {
    if (_isInitialized) return;

    final store = await ObjectBoxStoreManager().store;
    _box = store.box<NoteEmbedding>();
    _backfillLegacyHnswVectors();
    _isInitialized = true;
  }

  Condition<NoteEmbedding> _unindexedCondition() => NoteEmbedding_.vector384
      .isNull()
      .and(NoteEmbedding_.vector768.isNull())
      .and(NoteEmbedding_.vector1536.isNull())
      .and(NoteEmbedding_.vector3072.isNull());

  void _backfillLegacyHnswVectors() {
    final query = _box.query(_unindexedCondition()).build();
    try {
      final legacyRows = query.find();
      if (legacyRows.isEmpty) return;

      final updated = <NoteEmbedding>[];
      for (final row in legacyRows) {
        final vec = row.embedding;
        switch (vec.length) {
          case 384:
            row.vector384 = Float32List.fromList(vec);
          case 768:
            row.vector768 = Float32List.fromList(vec);
          case 1536:
            row.vector1536 = Float32List.fromList(vec);
          case 3072:
            row.vector3072 = Float32List.fromList(vec);
          default:
            continue;
        }
        updated.add(row);
      }
      if (updated.isNotEmpty) {
        _box.putMany(updated);
      }
    } finally {
      query.close();
    }
  }

  bool _hasLegacyUnindexedRows() {
    final query = _box.query(_unindexedCondition()).build();
    try {
      return query.count() > 0;
    } finally {
      query.close();
    }
  }

  @override
  Future<void> saveEmbedding(NoteEmbedding embedding) async {
    _box.put(embedding);
  }

  @override
  Future<void> saveEmbeddings(List<NoteEmbedding> embeddings) async {
    _box.putMany(embeddings);
  }

  @override
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId) =>
      _box.query(NoteEmbedding_.noteId.equals(noteId)).build().find();

  @override
  List<NoteEmbedding> getAllEmbeddings() => _box.getAll();

  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) {
    if (allowedNoteIds != null && allowedNoteIds.isEmpty) return const [];
    if (maxResults <= 0) return const [];

    final totalCount = _box.count();
    if (totalCount == 0) return const [];

    // If any legacy rows lack HNSW vectors, fall back to brute-force so
    // unchanged notes are never silently dropped alongside newly indexed ones.
    if (_hasLegacyUnindexedRows()) return null;

    final hasExclusions = excludeNoteIds != null && excludeNoteIds.isNotEmpty;
    var fetchLimit = hasExclusions ? max(maxResults * 2, 20) : maxResults;

    while (true) {
      final hnswCondition = switch (queryVector.length) {
        384 => NoteEmbedding_.vector384.nearestNeighborsF32(queryVector, fetchLimit),
        768 => NoteEmbedding_.vector768.nearestNeighborsF32(queryVector, fetchLimit),
        1536 => NoteEmbedding_.vector1536.nearestNeighborsF32(queryVector, fetchLimit),
        3072 => NoteEmbedding_.vector3072.nearestNeighborsF32(queryVector, fetchLimit),
        _ => null,
      };
      if (hnswCondition == null) return null;

      var condition = hnswCondition;
      if (allowedNoteIds != null) {
        condition = condition.and(NoteEmbedding_.noteId.oneOf(allowedNoteIds.toList()));
      }
      if (hasExclusions) {
        condition = condition.and(NoteEmbedding_.noteId.notOneOf(excludeNoteIds.toList()));
      }

      final query = _box.query(condition).build();
      try {
        final hits = query.findWithScores();
        final out = <({NoteEmbedding embedding, double score})>[];
        for (final hit in hits) {
          final emb = hit.object;
          if (allowedNoteIds != null && !allowedNoteIds.contains(emb.noteId)) continue;
          if (hasExclusions && excludeNoteIds.contains(emb.noteId)) continue;
          out.add((embedding: emb, score: 1.0 - hit.score));
          if (out.length >= maxResults) break;
        }

        if (out.length >= maxResults || fetchLimit >= totalCount) {
          return out;
        }
        fetchLimit = min(fetchLimit * 2, totalCount);
      } finally {
        query.close();
      }
    }
  }

  @override
  Future<void> deleteByNoteId(int noteId) async {
    final embeddings = getEmbeddingsByNoteId(noteId);
    _box.removeMany(embeddings.map((e) => e.id).toList());
  }

  @override
  Future<void> deleteAll() async {
    _box.removeAll();
  }

  @override
  int get totalEmbeddings => _box.count();

  @override
  void dispose() {
    // Nothing to dispose — the shared Store is managed by ObjectBoxStoreManager.
  }
}

import 'dart:math';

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
    _isInitialized = true;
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

    final fetchLimit = excludeNoteIds != null && excludeNoteIds.isNotEmpty
        ? max(maxResults + excludeNoteIds.length * 4, maxResults * 2)
        : maxResults;

    final hnswCondition = switch (queryVector.length) {
      384 => NoteEmbedding_.vector384.nearestNeighborsF32(queryVector, fetchLimit),
      768 => NoteEmbedding_.vector768.nearestNeighborsF32(queryVector, fetchLimit),
      1536 => NoteEmbedding_.vector1536.nearestNeighborsF32(queryVector, fetchLimit),
      3072 => NoteEmbedding_.vector3072.nearestNeighborsF32(queryVector, fetchLimit),
      _ => null,
    };
    if (hnswCondition == null) return null;

    final condition = allowedNoteIds != null
        ? hnswCondition.and(NoteEmbedding_.noteId.oneOf(allowedNoteIds.toList()))
        : hnswCondition;

    final query = _box.query(condition).build();
    try {
      final hits = query.findWithScores();
      // Legacy rows created before HNSW properties have null vector<dim>;
      // fall back to brute-force over embeddingData until re-embedded.
      if (hits.isEmpty && _box.count() > 0) return null;

      final out = <({NoteEmbedding embedding, double score})>[];
      for (final hit in hits) {
        final emb = hit.object;
        if (allowedNoteIds != null && !allowedNoteIds.contains(emb.noteId)) continue;
        if (excludeNoteIds != null && excludeNoteIds.contains(emb.noteId)) continue;
        out.add((embedding: emb, score: 1.0 - hit.score));
        if (out.length >= maxResults) break;
      }
      return out;
    } finally {
      query.close();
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

import 'dart:math';

import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/services/ai/bm25_scorer.dart';
import 'package:trovara/core/services/ai/embedding_stats.dart';
import 'package:trovara/models/note_embedding.dart';

export 'package:trovara/core/services/ai/embedding_stats.dart';

/// A [NoteEmbedding] paired with its cosine similarity score.
class ScoredEmbedding {
  /// The embedding chunk that matched the query.
  final NoteEmbedding embedding;

  /// Cosine similarity score in the range [0, 1].
  /// Higher scores indicate greater relevance.
  final double score;

  ScoredEmbedding({required this.embedding, required this.score});

  @override
  String toString() =>
      'ScoredEmbedding(noteId: ${embedding.noteId}, chunk: ${embedding.chunkIndex}, score: ${score.toStringAsFixed(4)})';
}

/// Performs hybrid vector + lexical search over stored embeddings.
///
/// Dense retrieval uses native ObjectBox HNSW nearest-neighbor queries when
/// available for the query's embedding dimension, with a safe brute-force
/// cosine-similarity fallback for custom dimensions, in-memory test stubs,
/// or legacy rows. When `queryText` is provided, sparse Okapi BM25 lexical
/// scores are fused with dense rankings via Reciprocal Rank Fusion (RRF).
class VectorSearchService {
  final IEmbeddingRepository _repository;
  final Set<int>? Function()? _allowedNoteIdsProvider;

  VectorSearchService({required IEmbeddingRepository repository, Set<int>? Function()? allowedNoteIdsProvider})
    : _repository = repository,
      _allowedNoteIdsProvider = allowedNoteIdsProvider;

  // ═══════════════════════════════════════════════════════════════════════════
  //  Public API
  // ═══════════════════════════════════════════════════════════════════════════

  /// Find the top-K most relevant chunks for [queryEmbedding].
  ///
  /// When [queryText] is provided and non-empty, fuses dense vector similarity
  /// with sparse BM25 lexical scoring via Reciprocal Rank Fusion (RRF).
  /// When [queryText] is omitted or blank, performs pure dense similarity search.
  List<ScoredEmbedding> search(
    List<double> queryEmbedding, {
    String? queryText,
    int topK = 5,
    double minScore = 0.3,
    Set<int>? allowedNoteIds,
  }) {
    final effectiveAllowed = allowedNoteIds ?? _allowedNoteIdsProvider?.call();
    if (effectiveAllowed != null && effectiveAllowed.isEmpty) return [];

    final trimmedQuery = queryText?.trim() ?? '';
    if (trimmedQuery.isEmpty) {
      return _denseSearch(queryEmbedding, topK: topK, minScore: minScore, allowedNoteIds: effectiveAllowed);
    }

    final poolSize = max(topK * 3, 20);
    final denseRanked = _denseSearch(
      queryEmbedding,
      topK: poolSize,
      minScore: minScore,
      allowedNoteIds: effectiveAllowed,
    );

    final allEmbeddings = _repository.getAllEmbeddings();
    final scopedCorpus = effectiveAllowed == null
        ? allEmbeddings
        : allEmbeddings.where((e) => effectiveAllowed.contains(e.noteId)).toList();
    final bm25Ranked = Bm25Scorer.score(trimmedQuery, scopedCorpus, topK: poolSize);

    if (denseRanked.isEmpty && bm25Ranked.isEmpty) return [];
    return _fuseHybridRrf(denseRanked: denseRanked, bm25Ranked: bm25Ranked, topK: topK);
  }

  /// Find similar chunks, excluding embeddings from specific notes.
  ///
  /// Useful for finding related notes while excluding the current note.
  List<ScoredEmbedding> searchExcluding(
    List<double> queryEmbedding, {
    required Set<int> excludeNoteIds,
    int topK = 5,
    double minScore = 0.3,
    Set<int>? allowedNoteIds,
  }) {
    final effectiveAllowed = allowedNoteIds ?? _allowedNoteIdsProvider?.call();
    if (effectiveAllowed != null && effectiveAllowed.isEmpty) return [];

    return _denseSearch(
      queryEmbedding,
      topK: topK,
      minScore: minScore,
      allowedNoteIds: effectiveAllowed,
      excludeNoteIds: excludeNoteIds,
    );
  }

  List<ScoredEmbedding> _denseSearch(
    List<double> queryEmbedding, {
    required int topK,
    required double minScore,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) {
    if (queryEmbedding.isEmpty || topK <= 0) return [];

    final hnswResults = _repository.searchNearestNeighbors(
      queryEmbedding,
      maxResults: topK,
      allowedNoteIds: allowedNoteIds,
      excludeNoteIds: excludeNoteIds,
    );

    if (hnswResults != null) {
      final scored = <ScoredEmbedding>[];
      for (final hit in hnswResults) {
        final emb = hit.embedding;
        if (allowedNoteIds != null && !allowedNoteIds.contains(emb.noteId)) continue;
        if (excludeNoteIds != null && excludeNoteIds.contains(emb.noteId)) continue;
        if (emb.embedding.length != queryEmbedding.length) continue;
        if (hit.score >= minScore) {
          scored.add(ScoredEmbedding(embedding: emb, score: hit.score));
        }
      }
      scored.sort((a, b) => b.score.compareTo(a.score));
      if (scored.length >= topK || hnswResults.length < topK) {
        return scored.take(topK).toList();
      }
    }

    final allEmbeddings = _repository.getAllEmbeddings();
    if (allEmbeddings.isEmpty) return [];

    final scored = <ScoredEmbedding>[];
    for (final emb in allEmbeddings) {
      if (allowedNoteIds != null && !allowedNoteIds.contains(emb.noteId)) continue;
      if (excludeNoteIds != null && excludeNoteIds.contains(emb.noteId)) continue;

      final score = _cosineSimilarity(queryEmbedding, emb.embedding);
      if (score >= minScore) {
        scored.add(ScoredEmbedding(embedding: emb, score: score));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(topK).toList();
  }

  List<ScoredEmbedding> _fuseHybridRrf({
    required List<ScoredEmbedding> denseRanked,
    required List<({NoteEmbedding embedding, double score})> bm25Ranked,
    required int topK,
  }) {
    const rrfK = 60;
    const maxPossibleRrf = 2.0 / (rrfK + 1);
    final rrfByKey = <String, double>{};
    final denseScoreByKey = <String, double>{};
    final embeddingByKey = <String, NoteEmbedding>{};

    for (var i = 0; i < denseRanked.length; i++) {
      final item = denseRanked[i];
      final key = '${item.embedding.noteId}:${item.embedding.chunkIndex}';
      embeddingByKey[key] = item.embedding;
      denseScoreByKey[key] = item.score;
      rrfByKey[key] = (rrfByKey[key] ?? 0.0) + (1.0 / (rrfK + i + 1));
    }

    for (var i = 0; i < bm25Ranked.length; i++) {
      final item = bm25Ranked[i];
      final key = '${item.embedding.noteId}:${item.embedding.chunkIndex}';
      embeddingByKey.putIfAbsent(key, () => item.embedding);
      rrfByKey[key] = (rrfByKey[key] ?? 0.0) + (1.0 / (rrfK + i + 1));
    }

    final keys = rrfByKey.keys.toList()
      ..sort((a, b) {
        final byRrf = rrfByKey[b]!.compareTo(rrfByKey[a]!);
        if (byRrf != 0) return byRrf;
        final byDense = (denseScoreByKey[b] ?? 0.0).compareTo(denseScoreByKey[a] ?? 0.0);
        if (byDense != 0) return byDense;
        return a.compareTo(b);
      });

    return keys.take(topK).map((k) {
      final normalized = (rrfByKey[k]! / maxPossibleRrf).clamp(0.0, 1.0);
      return ScoredEmbedding(embedding: embeddingByKey[k]!, score: normalized);
    }).toList();
  }

  /// Find chunks similar to a specific note's content.
  ///
  /// Averages the embeddings of all chunks in the source note, then searches
  /// for similar chunks (excluding the source note itself).
  ///
  /// Returns empty list if the note has no embeddings.
  List<ScoredEmbedding> findSimilarToNote(int noteId, {int topK = 5, double minScore = 0.3}) {
    final noteEmbeddings = _repository.getEmbeddingsByNoteId(noteId);
    if (noteEmbeddings.isEmpty) return [];

    // Compute the average embedding for all chunks in the note
    final avgEmbedding = _averageEmbeddings(noteEmbeddings.map((e) => e.embedding).toList());

    return searchExcluding(avgEmbedding, excludeNoteIds: {noteId}, topK: topK, minScore: minScore);
  }

  /// Get statistics about the stored embeddings.
  EmbeddingStats getStats({Set<int>? allowedNoteIds}) {
    final effectiveAllowed = allowedNoteIds ?? _allowedNoteIdsProvider?.call();
    final allEmbeddings = _repository.getAllEmbeddings();
    final scopedEmbeddings = effectiveAllowed == null
        ? allEmbeddings
        : allEmbeddings.where((e) => effectiveAllowed.contains(e.noteId)).toList();
    if (scopedEmbeddings.isEmpty) {
      return EmbeddingStats(totalChunks: 0, uniqueNotes: 0, avgChunksPerNote: 0, embeddingDimension: 0);
    }

    final uniqueNoteIds = scopedEmbeddings.map((e) => e.noteId).toSet();

    return EmbeddingStats(
      totalChunks: scopedEmbeddings.length,
      uniqueNotes: uniqueNoteIds.length,
      avgChunksPerNote: scopedEmbeddings.length / uniqueNoteIds.length,
      embeddingDimension: scopedEmbeddings.first.embedding.length,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  Private Helpers
  // ═══════════════════════════════════════════════════════════════════════════

  /// Compute cosine similarity between two vectors.
  ///
  /// Returns a value in [0, 1] for normalized vectors (Gemini embeddings
  /// are typically normalized). Returns 0 if vectors have different lengths
  /// or if either has zero magnitude.
  double _cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length) return 0.0;

    double dotProduct = 0.0;
    double normA = 0.0;
    double normB = 0.0;

    for (int i = 0; i < a.length; i++) {
      dotProduct += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }

    final denominator = sqrt(normA) * sqrt(normB);
    if (denominator == 0) return 0.0;

    return dotProduct / denominator;
  }

  /// Compute the element-wise average of multiple embedding vectors.
  List<double> _averageEmbeddings(List<List<double>> embeddings) {
    if (embeddings.isEmpty) return [];
    if (embeddings.length == 1) return embeddings.first;

    final dimension = embeddings.first.length;
    final result = List<double>.filled(dimension, 0.0);
    var validCount = 0;

    for (final emb in embeddings) {
      if (emb.length != dimension) continue;
      validCount++;
      for (int i = 0; i < dimension; i++) {
        result[i] += emb[i];
      }
    }

    if (validCount == 0) return [];
    final count = validCount.toDouble();
    for (int i = 0; i < dimension; i++) {
      result[i] /= count;
    }

    return result;
  }
}

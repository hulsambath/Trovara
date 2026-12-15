import 'package:trovara/models/note_embedding.dart';

/// Interface for embedding persistence operations.
///
/// Follows Interface Segregation Principle — only embedding-related operations.
abstract class IEmbeddingRepository {
  /// Initialize the repository (open ObjectBox box).
  Future<void> initialize();

  /// Save a single embedding entry.
  Future<void> saveEmbedding(NoteEmbedding embedding);

  /// Save multiple embeddings in a batch.
  Future<void> saveEmbeddings(List<NoteEmbedding> embeddings);

  /// Get all embedding chunks for a specific note.
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId);

  /// Get all stored embeddings (used for brute-force fallback and lexical search).
  List<NoteEmbedding> getAllEmbeddings();

  /// Native HNSW nearest-neighbor search returning `(embedding, cosineSimilarity)`
  /// pairs sorted by descending similarity, or `null` if HNSW is unavailable
  /// for [queryVector.length] or unsupported by this repository.
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  });

  /// Delete all embeddings for a specific note.
  Future<void> deleteByNoteId(int noteId);

  /// Delete all embeddings (e.g. on model version upgrade).
  Future<void> deleteAll();

  /// Total number of stored embedding entries.
  int get totalEmbeddings;

  /// Dispose the repository.
  void dispose();
}

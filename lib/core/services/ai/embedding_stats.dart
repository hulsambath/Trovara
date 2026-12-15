/// Statistics about the embedding store.
class EmbeddingStats {
  /// Total number of embedding chunks stored.
  final int totalChunks;

  /// Number of unique notes with embeddings.
  final int uniqueNotes;

  /// Average number of chunks per note.
  final double avgChunksPerNote;

  /// Dimension of the embedding vectors (e.g. 384 for ONNX, 768 for Gemini).
  final int embeddingDimension;

  EmbeddingStats({
    required this.totalChunks,
    required this.uniqueNotes,
    required this.avgChunksPerNote,
    required this.embeddingDimension,
  });

  @override
  String toString() =>
      'EmbeddingStats('
      'totalChunks: $totalChunks, '
      'uniqueNotes: $uniqueNotes, '
      'avgChunksPerNote: ${avgChunksPerNote.toStringAsFixed(2)}, '
      'dimension: $embeddingDimension)';
}

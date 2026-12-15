import 'dart:typed_data';

import 'package:objectbox/objectbox.dart';

/// Stores a single embedding vector for a chunk of a note's content.
///
/// A note may have multiple [NoteEmbedding] entries when the content is long
/// enough to be split into overlapping chunks.
///
/// Stores both a serialized [embeddingData] string (for arbitrary-dimension
/// fallback and legacy compatibility) and per-dimension HNSW-indexed
/// [Float32List] fields ([vector384], [vector768], [vector1536], [vector3072])
/// for fast native ObjectBox ANN search across ONNX and cloud providers.
@Entity()
class NoteEmbedding {
  @Id()
  int id;

  /// The ID of the [Note] this embedding belongs to.
  @Index()
  int noteId;

  /// Zero-based index of this chunk within the note.
  /// A short note has a single chunk (index 0).
  int chunkIndex;

  /// The plain-text chunk that was embedded.
  /// Stored so it can be returned as retrieval context without re-parsing.
  String chunkText;

  /// The embedding vector serialized as a comma-separated string of doubles.
  /// Embedding vectors are model-dependent (dimension varies by provider/model).
  String embeddingData;

  /// Native ObjectBox HNSW index for 384-dim vectors (on-device ONNX bge-small).
  @HnswIndex(dimensions: 384, distanceType: VectorDistanceType.cosine)
  Float32List? vector384;

  /// Native ObjectBox HNSW index for 768-dim vectors (Gemini text-embedding-004).
  @HnswIndex(dimensions: 768, distanceType: VectorDistanceType.cosine)
  Float32List? vector768;

  /// Native ObjectBox HNSW index for 1536-dim vectors (OpenAI text-embedding-3-small).
  @HnswIndex(dimensions: 1536, distanceType: VectorDistanceType.cosine)
  Float32List? vector1536;

  /// Native ObjectBox HNSW index for 3072-dim vectors (OpenAI large / Gemini embedding-001).
  @HnswIndex(dimensions: 3072, distanceType: VectorDistanceType.cosine)
  Float32List? vector3072;

  /// The embedding model version used (e.g. "text-embedding-004").
  /// Used to detect stale embeddings when the model is upgraded.
  String modelVersion;

  /// Deterministic signature of the exact text passed to the embeddings
  /// API (per note), including chunking parameters.
  ///
  /// Used to detect stale embeddings when the note content changes while
  /// ignoring metadata-only `Note.updatedAt` churn.
  String contentSignature;

  /// Timestamp when this embedding was generated.
  DateTime createdAt;

  /// The [Note.updatedAt] at the time of embedding.
  /// Used to detect if the note content has changed and needs re-embedding.
  DateTime noteUpdatedAt;

  NoteEmbedding({
    this.id = 0,
    required this.noteId,
    required this.chunkIndex,
    required this.chunkText,
    required this.embeddingData,
    required this.modelVersion,
    this.contentSignature = '',
    DateTime? createdAt,
    required this.noteUpdatedAt,
    this.vector384,
    this.vector768,
    this.vector1536,
    this.vector3072,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Constructs a [NoteEmbedding] from a raw [vector], populating both
  /// [embeddingData] and the matching HNSW-indexed [Float32List] property.
  factory NoteEmbedding.fromVector({
    int id = 0,
    required int noteId,
    required int chunkIndex,
    required String chunkText,
    required List<double> vector,
    required String modelVersion,
    String contentSignature = '',
    DateTime? createdAt,
    required DateTime noteUpdatedAt,
  }) => NoteEmbedding(
    id: id,
    noteId: noteId,
    chunkIndex: chunkIndex,
    chunkText: chunkText,
    embeddingData: serializeEmbedding(vector),
    modelVersion: modelVersion,
    contentSignature: contentSignature,
    createdAt: createdAt,
    noteUpdatedAt: noteUpdatedAt,
    vector384: vector.length == 384 ? Float32List.fromList(vector) : null,
    vector768: vector.length == 768 ? Float32List.fromList(vector) : null,
    vector1536: vector.length == 1536 ? Float32List.fromList(vector) : null,
    vector3072: vector.length == 3072 ? Float32List.fromList(vector) : null,
  );

  /// Deserialize the embedding back to a [List<double>].
  List<double> get embedding {
    if (embeddingData.isNotEmpty) {
      return embeddingData.split(',').map((s) => double.parse(s.trim())).toList();
    }
    final vec = vector384 ?? vector768 ?? vector1536 ?? vector3072;
    return vec != null ? vec.toList() : const [];
  }

  /// Serialize a [List<double>] into the comma-separated storage format.
  static String serializeEmbedding(List<double> vector) => vector.map((d) => d.toStringAsFixed(8)).join(',');
}

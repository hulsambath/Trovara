import 'package:flutter_test/flutter_test.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/services/ai/vector_search_service.dart';
import 'package:trovara/models/note_embedding.dart';
import '../test_support.dart';

/// A mock implementation of [IEmbeddingRepository] for testing.
class MockEmbeddingRepository implements IEmbeddingRepository {
  final List<NoteEmbedding> _embeddings = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> saveEmbedding(NoteEmbedding embedding) async {
    _embeddings.add(embedding);
  }

  @override
  Future<void> saveEmbeddings(List<NoteEmbedding> embeddings) async {
    _embeddings.addAll(embeddings);
  }

  @override
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId) => _embeddings.where((e) => e.noteId == noteId).toList();

  @override
  List<NoteEmbedding> getAllEmbeddings() => List.unmodifiable(_embeddings);

  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) => null;

  @override
  Future<void> deleteByNoteId(int noteId) async {
    _embeddings.removeWhere((e) => e.noteId == noteId);
  }

  @override
  Future<void> deleteAll() async {
    _embeddings.clear();
  }

  @override
  int get totalEmbeddings => _embeddings.length;

  @override
  void dispose() {}

  void addTestEmbedding({
    required int noteId,
    required List<double> vector,
    int chunkIndex = 0,
    String chunkText = 'test chunk',
  }) {
    _embeddings.add(
      NoteEmbedding(
        noteId: noteId,
        chunkIndex: chunkIndex,
        chunkText: chunkText,
        embeddingData: NoteEmbedding.serializeEmbedding(vector),
        modelVersion: 'text-embedding-004',
        noteUpdatedAt: DateTime.now(),
      ),
    );
  }
}

void main() {
  group('VectorSearchService', () {
    late MockEmbeddingRepository mockRepository;
    late VectorSearchService service;

    setUp(() {
      mockRepository = MockEmbeddingRepository();
      service = VectorSearchService(repository: mockRepository);
    });

    group('cosineSimilarity', () {
      patrolTest('identical vectors have similarity 1.0', ($) async {
        final vector = [1.0, 0.0, 0.0];
        mockRepository.addTestEmbedding(noteId: 1, vector: vector);

        final results = service.search(vector, minScore: 0.0);

        expect(results.length, 1);
        expect(results.first.score, closeTo(1.0, 0.0001));
      });

      patrolTest('orthogonal vectors have similarity 0.0', ($) async {
        // [1, 0] and [0, 1] are orthogonal
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0]);

        final results = service.search([0.0, 1.0], minScore: 0.0);

        expect(results.length, 1);
        expect(results.first.score, closeTo(0.0, 0.0001));
      });

      patrolTest('opposite vectors have similarity -1.0', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0]);

        // Opposite direction - use very low minScore to capture negative similarity
        final results = service.search([-1.0, 0.0], minScore: -1.0);

        expect(results.length, 1);
        expect(results.first.score, closeTo(-1.0, 0.0001));
      });

      patrolTest('similar vectors have high similarity', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.1, 0.0]);

        final results = service.search([1.0, 0.0, 0.0], minScore: 0.0);

        expect(results.length, 1);
        expect(results.first.score, greaterThan(0.9));
      });
    });

    group('search', () {
      patrolTest('returns empty list when no embeddings exist', ($) async {
        final results = service.search([1.0, 0.0, 0.0]);
        expect(results, isEmpty);
      });

      patrolTest('returns results sorted by descending score', ($) async {
        // Three vectors with decreasing similarity to [1, 0, 0]
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]); // exact match
        mockRepository.addTestEmbedding(noteId: 2, vector: [0.9, 0.1, 0.0]); // close
        mockRepository.addTestEmbedding(noteId: 3, vector: [0.5, 0.5, 0.0]); // less similar

        final results = service.search([1.0, 0.0, 0.0], minScore: 0.0);

        expect(results.length, 3);
        expect(results[0].embedding.noteId, 1);
        expect(results[1].embedding.noteId, 2);
        expect(results[2].embedding.noteId, 3);
        expect(results[0].score, greaterThan(results[1].score));
        expect(results[1].score, greaterThan(results[2].score));
      });

      patrolTest('respects topK limit', ($) async {
        for (int i = 1; i <= 10; i++) {
          mockRepository.addTestEmbedding(noteId: i, vector: [1.0, 0.0, 0.0]);
        }

        final results = service.search([1.0, 0.0, 0.0], topK: 3, minScore: 0.0);

        expect(results.length, 3);
      });

      patrolTest('filters by minScore', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]); // score ~1.0
        mockRepository.addTestEmbedding(noteId: 2, vector: [0.7, 0.7, 0.0]); // score ~0.7
        mockRepository.addTestEmbedding(noteId: 3, vector: [0.0, 1.0, 0.0]); // score ~0.0

        final results = service.search([1.0, 0.0, 0.0], minScore: 0.5);

        expect(results.length, 2);
        expect(results.every((r) => r.score >= 0.5), isTrue);
      });

      patrolTest('handles multiple chunks from same note', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, chunkIndex: 0, vector: [1.0, 0.0, 0.0], chunkText: 'chunk 0');
        mockRepository.addTestEmbedding(noteId: 1, chunkIndex: 1, vector: [0.9, 0.1, 0.0], chunkText: 'chunk 1');

        final results = service.search([1.0, 0.0, 0.0], minScore: 0.0);

        expect(results.length, 2);
        expect(results.every((r) => r.embedding.noteId == 1), isTrue);
      });
    });

    group('searchExcluding', () {
      patrolTest('excludes specified note IDs', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]);
        mockRepository.addTestEmbedding(noteId: 2, vector: [1.0, 0.0, 0.0]);
        mockRepository.addTestEmbedding(noteId: 3, vector: [1.0, 0.0, 0.0]);

        final results = service.searchExcluding([1.0, 0.0, 0.0], excludeNoteIds: {1, 2}, minScore: 0.0);

        expect(results.length, 1);
        expect(results.first.embedding.noteId, 3);
      });
    });

    group('findSimilarToNote', () {
      patrolTest('returns empty list if note has no embeddings', ($) async {
        final results = service.findSimilarToNote(999);
        expect(results, isEmpty);
      });

      patrolTest('finds similar notes excluding the source note', ($) async {
        // Source note (id: 1) with one chunk
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]);
        // Similar note (id: 2)
        mockRepository.addTestEmbedding(noteId: 2, vector: [0.95, 0.05, 0.0]);
        // Less similar note (id: 3)
        mockRepository.addTestEmbedding(noteId: 3, vector: [0.5, 0.5, 0.0]);

        final results = service.findSimilarToNote(1, minScore: 0.0);

        expect(results.length, 2);
        expect(results.every((r) => r.embedding.noteId != 1), isTrue);
        expect(results[0].embedding.noteId, 2); // Most similar
      });

      patrolTest('averages multiple chunks from source note', ($) async {
        // Source note with two chunks
        mockRepository.addTestEmbedding(noteId: 1, chunkIndex: 0, vector: [1.0, 0.0, 0.0]);
        mockRepository.addTestEmbedding(noteId: 1, chunkIndex: 1, vector: [0.0, 1.0, 0.0]);
        // Target note: average of source chunks is [0.5, 0.5, 0.0]
        mockRepository.addTestEmbedding(noteId: 2, vector: [0.5, 0.5, 0.0]);

        final results = service.findSimilarToNote(1, minScore: 0.0);

        expect(results.length, 1);
        expect(results.first.embedding.noteId, 2);
        expect(results.first.score, greaterThan(0.9));
      });
    });

    group('getStats', () {
      patrolTest('returns zeros when no embeddings exist', ($) async {
        final stats = service.getStats();

        expect(stats.totalChunks, 0);
        expect(stats.uniqueNotes, 0);
        expect(stats.avgChunksPerNote, 0);
        expect(stats.embeddingDimension, 0);
      });

      patrolTest('correctly calculates statistics', ($) async {
        // 3 chunks across 2 notes
        mockRepository.addTestEmbedding(noteId: 1, chunkIndex: 0, vector: [1.0, 0.0, 0.0]);
        mockRepository.addTestEmbedding(noteId: 1, chunkIndex: 1, vector: [0.9, 0.1, 0.0]);
        mockRepository.addTestEmbedding(noteId: 2, chunkIndex: 0, vector: [0.5, 0.5, 0.0]);

        final stats = service.getStats();

        expect(stats.totalChunks, 3);
        expect(stats.uniqueNotes, 2);
        expect(stats.avgChunksPerNote, 1.5);
        expect(stats.embeddingDimension, 3);
      });
    });

    group('userId / allowedNoteIds isolation', () {
      patrolTest('search excludes embeddings outside allowedNoteIds', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]);
        mockRepository.addTestEmbedding(noteId: 2, vector: [0.95, 0.05, 0.0]);

        final results = service.search([1.0, 0.0, 0.0], allowedNoteIds: {2}, minScore: 0.0);

        expect(results, hasLength(1));
        expect(results.first.embedding.noteId, 2);
      });

      patrolTest('search returns empty when allowedNoteIds is empty', ($) async {
        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]);

        final results = service.search([1.0, 0.0, 0.0], allowedNoteIds: {}, minScore: 0.0);

        expect(results, isEmpty);
      });

      patrolTest('allowedNoteIdsProvider scopes search and getStats dynamically', ($) async {
        var allowed = <int>{1};
        final scopedService = VectorSearchService(
          repository: mockRepository,
          allowedNoteIdsProvider: () => allowed,
        );

        mockRepository.addTestEmbedding(noteId: 1, vector: [1.0, 0.0, 0.0]);
        mockRepository.addTestEmbedding(noteId: 2, vector: [1.0, 0.0, 0.0]);

        final user1Results = scopedService.search([1.0, 0.0, 0.0], minScore: 0.0);
        expect(user1Results.map((r) => r.embedding.noteId), equals([1]));
        expect(scopedService.getStats().uniqueNotes, 1);

        allowed = <int>{2};
        final user2Results = scopedService.search([1.0, 0.0, 0.0], minScore: 0.0);
        expect(user2Results.map((r) => r.embedding.noteId), equals([2]));
        expect(scopedService.getStats().uniqueNotes, 1);

        allowed = <int>{};
        expect(scopedService.search([1.0, 0.0, 0.0], minScore: 0.0), isEmpty);
        expect(scopedService.getStats().totalChunks, 0);
      });
    });

    group('hybrid dense + BM25 lexical search', () {
      patrolTest('surfaces exact project code via BM25 even when dense score is below minScore', ($) async {
        // Orthogonal vector (cosine=0.0 < minScore=0.5), but exact lexical match for PRJ-409.
        mockRepository.addTestEmbedding(
          noteId: 1,
          vector: [0.0, 1.0, 0.0],
          chunkText: 'Sprint kickoff for PRJ-409 with Alice on 2026-12-15.',
        );
        mockRepository.addTestEmbedding(
          noteId: 2,
          vector: [0.9, 0.1, 0.0],
          chunkText: 'General grocery shopping list and weekend errands.',
        );

        final results = service.search([1.0, 0.0, 0.0], queryText: 'PRJ-409', minScore: 0.5, topK: 5);

        expect(results.map((r) => r.embedding.noteId), contains(1));
      });

      patrolTest('boosts chunk matching both dense vector and BM25 above single-signal matches', ($) async {
        mockRepository.addTestEmbedding(
          noteId: 1,
          vector: [0.95, 0.05, 0.0],
          chunkText: 'Unrelated text about cooking pasta.',
        );
        mockRepository.addTestEmbedding(
          noteId: 2,
          vector: [0.92, 0.08, 0.0],
          chunkText: 'Quarterly review for Project Atlas on 2026-12-15.',
        );

        final results = service.search(
          [1.0, 0.0, 0.0],
          queryText: 'Project Atlas 2026-12-15',
          minScore: 0.3,
          topK: 5,
        );

        expect(results, hasLength(2));
        expect(results.first.embedding.noteId, 2);
      });

      patrolTest('enforces allowedNoteIds isolation on both dense and BM25', ($) async {
        mockRepository.addTestEmbedding(
          noteId: 1,
          vector: [1.0, 0.0, 0.0],
          chunkText: 'Secret PRJ-999 roadmap for user A',
        );
        mockRepository.addTestEmbedding(
          noteId: 2,
          vector: [0.0, 1.0, 0.0],
          chunkText: 'Public PRJ-999 summary for user B',
        );

        final results = service.search(
          [1.0, 0.0, 0.0],
          queryText: 'PRJ-999',
          allowedNoteIds: {2},
          minScore: 0.3,
        );

        expect(results, hasLength(1));
        expect(results.first.embedding.noteId, 2);
      });
    });

    group('HNSW native path & dimension guards', () {
      patrolTest('uses searchNearestNeighbors when available and filters dimension mismatches', ($) async {
        final hnswRepo = _HnswStubEmbeddingRepository(
          hits: [
            (
              embedding: NoteEmbedding(
                noteId: 1,
                chunkIndex: 0,
                chunkText: 'Mismatched 2D',
                embeddingData: NoteEmbedding.serializeEmbedding([1.0, 0.0]),
                modelVersion: 'm',
                noteUpdatedAt: DateTime.now(),
              ),
              score: 0.99,
            ),
            (
              embedding: NoteEmbedding(
                noteId: 2,
                chunkIndex: 0,
                chunkText: 'Disallowed note',
                embeddingData: NoteEmbedding.serializeEmbedding([1.0, 0.0, 0.0]),
                modelVersion: 'm',
                noteUpdatedAt: DateTime.now(),
              ),
              score: 0.95,
            ),
            (
              embedding: NoteEmbedding(
                noteId: 3,
                chunkIndex: 0,
                chunkText: 'Valid 3D hit',
                embeddingData: NoteEmbedding.serializeEmbedding([0.9, 0.1, 0.0]),
                modelVersion: 'm',
                noteUpdatedAt: DateTime.now(),
              ),
              score: 0.90,
            ),
          ],
        );
        final hnswService = VectorSearchService(repository: hnswRepo);

        final results = hnswService.search([1.0, 0.0, 0.0], allowedNoteIds: {1, 3}, minScore: 0.5);

        expect(hnswRepo.hnswCalled, isTrue);
        expect(results, hasLength(1));
        expect(results.first.embedding.noteId, 3);
      });

      patrolTest('mixed DB returns legacy unindexed chunks alongside HNSW-indexed rows', ($) async {
        final mixedRepo = _MixedDbStubEmbeddingRepository(
          embeddings: [
            // Newly indexed 384-dim row
            NoteEmbedding.fromVector(
              noteId: 1,
              chunkIndex: 0,
              chunkText: 'Newly indexed note',
              vector: List<double>.generate(384, (i) => i < 2 ? 0.7 : 0.0),
              modelVersion: 'bge-small',
              noteUpdatedAt: DateTime.now(),
            ),
            // Legacy unindexed 384-dim row (vector384 == null, only embeddingData)
            NoteEmbedding(
              noteId: 2,
              chunkIndex: 0,
              chunkText: 'Unchanged legacy note',
              embeddingData: NoteEmbedding.serializeEmbedding(List<double>.generate(384, (i) => i == 0 ? 1.0 : 0.0)),
              modelVersion: 'bge-small',
              noteUpdatedAt: DateTime.now(),
            ),
          ],
        );
        final mixedService = VectorSearchService(repository: mixedRepo);
        final query = List<double>.generate(384, (i) => i == 0 ? 1.0 : 0.0);

        final results = mixedService.search(query, topK: 5, minScore: 0.5, allowedNoteIds: {1, 2});

        expect(results, hasLength(2));
        expect(results.map((r) => r.embedding.noteId), equals([2, 1]));
      });

      patrolTest('findSimilarToNote returns topK non-excluded hits even when excluded note saturates candidates', (
        $,
      ) async {
        // Note 1 has 12 chunks all identical to query; Notes 2, 3, 4 have 1 chunk each.
        final saturatedHits = <({NoteEmbedding embedding, double score})>[];
        final allEmbeddings = <NoteEmbedding>[];
        for (var c = 0; c < 12; c++) {
          final emb = NoteEmbedding(
            noteId: 1,
            chunkIndex: c,
            chunkText: 'Excluded chunk $c',
            embeddingData: NoteEmbedding.serializeEmbedding([1.0, 0.0, 0.0]),
            modelVersion: 'm',
            noteUpdatedAt: DateTime.now(),
          );
          allEmbeddings.add(emb);
          saturatedHits.add((embedding: emb, score: 1.0));
        }
        for (var id = 2; id <= 4; id++) {
          allEmbeddings.add(
            NoteEmbedding(
              noteId: id,
              chunkIndex: 0,
              chunkText: 'Other note $id',
              embeddingData: NoteEmbedding.serializeEmbedding([0.8, 0.2, 0.0]),
              modelVersion: 'm',
              noteUpdatedAt: DateTime.now(),
            ),
          );
        }

        final saturatedRepo = _SaturatedExclusionRepo(allEmbeddings: allEmbeddings, hnswHits: saturatedHits);
        final saturatedService = VectorSearchService(repository: saturatedRepo);

        final results = saturatedService.findSimilarToNote(1, topK: 3, minScore: 0.5);

        expect(results, hasLength(3));
        expect(results.every((r) => r.embedding.noteId != 1), isTrue);
        expect(results.map((r) => r.embedding.noteId).toSet(), equals({2, 3, 4}));
      });
    });
  });
}

class _MixedDbStubEmbeddingRepository extends MockEmbeddingRepository {
  final List<NoteEmbedding> embeddings;

  _MixedDbStubEmbeddingRepository({required this.embeddings});

  @override
  List<NoteEmbedding> getAllEmbeddings() => embeddings;

  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) => null;
}

class _SaturatedExclusionRepo extends MockEmbeddingRepository {
  final List<NoteEmbedding> allEmbeddings;
  final List<({NoteEmbedding embedding, double score})> hnswHits;

  _SaturatedExclusionRepo({required this.allEmbeddings, required this.hnswHits});

  @override
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId) => allEmbeddings.where((e) => e.noteId == noteId).toList();

  @override
  List<NoteEmbedding> getAllEmbeddings() => allEmbeddings;

  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) => hnswHits.take(maxResults).toList();
}

class _HnswStubEmbeddingRepository extends MockEmbeddingRepository {
  final List<({NoteEmbedding embedding, double score})> hits;
  bool hnswCalled = false;

  _HnswStubEmbeddingRepository({required this.hits});

  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) {
    hnswCalled = true;
    return hits;
  }
}

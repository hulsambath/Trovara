import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/services/ai/_providers/onnx_embedding_provider.dart';
import 'package:trovara/core/services/ai/document_resolver_service.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/llm_client.dart';
import 'package:trovara/core/services/ai/multi_query_expansion_service.dart';
import 'package:trovara/core/services/ai/on_device_model_manifest.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/core/services/ai/prompt_builder_service.dart';
import 'package:trovara/core/services/ai/query_rewrite_service.dart';
import 'package:trovara/core/services/ai/rag_service.dart';
import 'package:trovara/core/services/ai/vector_search_service.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/notes/custom_tag_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/repository/interfaces/custom_tag_repository.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
import 'package:trovara/models/custom_tag.dart';
import 'package:trovara/models/folder.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/models/note_embedding.dart';

import '../../test_support.dart';

class _StubEmbeddingRepo implements IEmbeddingRepository {
  final List<NoteEmbedding> _items = [];

  @override
  Future<void> initialize() async {}
  @override
  Future<void> saveEmbedding(NoteEmbedding embedding) async => _items.add(embedding);
  @override
  Future<void> saveEmbeddings(List<NoteEmbedding> embeddings) async => _items.addAll(embeddings);
  @override
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId) => _items.where((e) => e.noteId == noteId).toList();
  @override
  List<NoteEmbedding> getAllEmbeddings() => List.unmodifiable(_items);
  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) => null;
  @override
  Future<void> deleteByNoteId(int noteId) async => _items.removeWhere((e) => e.noteId == noteId);
  @override
  Future<void> deleteAll() async => _items.clear();
  @override
  int get totalEmbeddings => _items.length;
  @override
  void dispose() {}
}

class _FakeOnnxProvider extends OnnxEmbeddingProvider {
  bool? lastIsQuery;
  bool disposed = false;

  _FakeOnnxProvider()
    : super(
        encoderPath: '/tmp/encoder.onnx',
        tokenizerPath: '/tmp/tokenizer.spm',
        embeddingDim: OnDeviceModelManifest.embeddingDim,
      );

  @override
  Future<List<double>?> embed(String text, {required bool isQuery}) async {
    lastIsQuery = isQuery;
    return [1.0, 0.0, 0.0];
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _TrackingRewriteService extends QueryRewriteService {
  int callCount = 0;
  _TrackingRewriteService() : super(llmClient: LlmClient(apiKey: 'cloud-key'));

  @override
  Future<String> rewrite(String userQuery, {String? conversationContext}) async {
    callCount++;
    return userQuery;
  }
}

class _TrackingExpandService extends MultiQueryExpansionService {
  int callCount = 0;
  _TrackingExpandService() : super(llmClient: LlmClient(apiKey: 'cloud-key'));

  @override
  Future<List<String>> expand(String rewrittenQuery, {int count = 3}) async {
    callCount++;
    return [rewrittenQuery];
  }
}

class _StubNoteRepo implements INoteRepository {
  @override
  Future<void> initialize() async {}
  @override
  List<Note> getActiveNotes() => [];
  @override
  List<Note> getActiveNotesForUser(String? userId) => [];
  @override
  List<Note> getAllNotes() => [];
  @override
  Note? getNoteById(int id) => null;
  @override
  Note? getNoteBySync(String syncId) => null;
  @override
  List<Note> searchNotes(String query) => [];
  @override
  List<Note> searchNotesForUser(String? userId, String query) => [];
  @override
  List<Note> getNotesByFolder(String folderId) => [];
  @override
  List<Note> getNotesByFolderForUser(String? userId, String folderId) => [];
  @override
  List<Note> getFavoriteNotes() => [];
  @override
  List<Note> getFavoriteNotesForUser(String? userId) => [];
  @override
  List<Note> getArchivedNotes() => [];
  @override
  List<Note> getArchivedNotesForUser(String? userId) => [];
  @override
  List<Note> getNotesByTag(String tag) => [];
  @override
  List<String> getAllTags() => [];
  @override
  List<Note> getDeletedNotes() => [];
  @override
  List<Note> getDeletedNotesForUser(String? userId) => [];
  @override
  Future<Note> createNote({String? title, String? contentJson, String? folderId, List<int>? customTagIds, String? userId}) async =>
      Note(title: '', contentJson: '[]');
  @override
  Future<Note> createNoteWithTimestamps({
    String? syncId,
    String? title,
    String? contentJson,
    String? folderId,
    List<int> customTagIds = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
    bool isFavorite = false,
    bool isArchived = false,
    bool isDeleted = false,
    DateTime? deletedAt,
    String? userId,
    List<String>? moodTags,
    List<String>? activityTags,
    List<String>? timeTags,
    List<String>? personalGrowthTags,
  }) async => Note(title: '', contentJson: '[]');
  @override
  Future<void> updateNote(Note note, {bool preserveTimestamps = false}) async {}
  @override
  Future<void> deleteNote(int id) async {}
  @override
  int get totalNotes => 0;
  @override
  int get totalWords => 0;
  @override
  int get totalCharacters => 0;
  @override
  void addListener(Function() listener) {}
  @override
  void removeListener(Function() listener) {}
  @override
  void dispose() {}
}

class _StubFolderRepo implements IFolderRepository {
  @override
  Future<void> initialize() async {}
  @override
  List<Folder> getAllFolders() => [];
  @override
  Folder? getFolderById(String folderId) => null;
  @override
  Folder? getDefaultFolder() => null;
  @override
  Future<Folder> createFolder({required String name, String? description, String? color}) async =>
      Folder(name: name, folderId: '1');
  @override
  Future<Folder> createFolderWithTimestamps({
    required String folderId,
    required String name,
    String? description,
    String? color,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool isDefault = false,
    int noteCount = 0,
  }) async => Folder(name: name, folderId: folderId);
  @override
  Future<void> updateFolder(Folder folder) async {}
  @override
  Future<void> deleteFolder(String folderId) async {}
  @override
  void addListener(Function() listener) {}
  @override
  void removeListener(Function() listener) {}
  @override
  void dispose() {}
}

class _StubTagRepo implements ICustomTagRepository {
  @override
  Future<void> initialize() async {}
  @override
  Future<CustomTag> createCustomTag(String name, {String? color}) async => CustomTag(name: name);
  @override
  CustomTag? getCustomTagById(int id) => null;
  @override
  CustomTag? getCustomTagByName(String name) => null;
  @override
  List<CustomTag> getAllCustomTags() => [];
  @override
  List<CustomTag> getMostUsedCustomTags() => [];
  @override
  List<CustomTag> getCustomTagsSortedByName() => [];
  @override
  List<CustomTag> getNewestCustomTags() => [];
  @override
  List<CustomTag> searchCustomTags(String query) => [];
  @override
  List<CustomTag> getUnusedCustomTags() => [];
  @override
  List<CustomTag> getCustomTagsInUse() => [];
  @override
  Future<void> updateCustomTag(CustomTag customTag) async {}
  @override
  Future<void> deleteCustomTag(int id) async {}
  @override
  Future<void> deleteUnusedCustomTags() async {}
  @override
  Map<String, int> getCustomTagStatistics() => {};
  @override
  bool customTagExists(String name) => false;
  @override
  bool customTagExistsById(int id) => false;
  @override
  List<CustomTag> getCustomTagsByIds(List<int> ids) => [];
  @override
  void addListener(Function() listener) {}
  @override
  void removeListener(Function() listener) {}
}

void main() {
  group('EmbeddingService ONNX wiring', () {
    patrolTest('isAvailable tracks ONNX provider readiness and routes query vs passage', ($) async {
      final repo = _StubEmbeddingRepo();
      final fakeOnnx = _FakeOnnxProvider();
      final service = EmbeddingService(
        embeddingRepository: repo,
        provider: EmbeddingProvider.onnx,
        apiKey: '',
        modelName: EmbeddingService.defaultOnnxEmbeddingModel,
        onnxProvider: fakeOnnx,
      );

      expect(service.isAvailable, isFalse);
      await service.initialize();
      expect(service.isAvailable, isTrue);

      final queryVec = await service.embedQuery('morning routine');
      expect(queryVec, [1.0, 0.0, 0.0]);
      expect(fakeOnnx.lastIsQuery, isTrue);

      final note = Note(title: 'Morning', contentJson: '[{"insert":"Walk outside\\n"}]')..id = 42;
      await service.embedNote(note);
      expect(fakeOnnx.lastIsQuery, isFalse);
      expect(repo.getEmbeddingsByNoteId(42), isNotEmpty);

      await service.deactivateOnnx();
      expect(fakeOnnx.disposed, isTrue);
      expect(service.isAvailable, isFalse);
    });

    patrolTest('OnDeviceModelService.tryLoadLocal and deleteModel manage disk state', ($) async {
      await $.tester.runAsync(() async {
        final tempDir = await Directory.systemTemp.createTemp('trovara_onnx_test_');
        final modelService = OnDeviceModelService(docsDirResolver: () async => tempDir);
        try {
          expect(await modelService.tryLoadLocal(), isFalse);
          expect(modelService.isReady, isFalse);

          final versionDir = Directory(p.join(tempDir.path, 'embedding_models', OnDeviceModelManifest.version));
          await versionDir.create(recursive: true);
          await File(p.join(versionDir.path, 'encoder.onnx')).writeAsBytes([1, 2, 3]);
          await File(p.join(versionDir.path, 'tokenizer.spm')).writeAsBytes([4, 5, 6]);

          expect(await modelService.tryLoadLocal(), isTrue);
          expect(modelService.isReady, isTrue);

          await modelService.deleteModel();
          expect(modelService.isReady, isFalse);
          expect(await versionDir.exists(), isFalse);
        } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
      });
    });

    patrolTest('P1: setPreferOnDevice(true) overrides cloud provider and bypasses cloud rewrite', ($) async {
      final repo = _StubEmbeddingRepo();
      final fakeOnnx = _FakeOnnxProvider();
      final cloudAndOnnxService = EmbeddingService(
        embeddingRepository: repo,
        provider: EmbeddingProvider.gemini,
        apiKey: 'fake-cloud-key',
        modelName: EmbeddingService.defaultGeminiEmbeddingModel,
        onnxProvider: fakeOnnx,
      );
      await cloudAndOnnxService.initialize();
      expect(cloudAndOnnxService.provider, EmbeddingProvider.gemini);

      await cloudAndOnnxService.setPreferOnDevice(true);
      expect(cloudAndOnnxService.provider, EmbeddingProvider.onnx);
      expect(cloudAndOnnxService.isAvailable, isTrue);

      await cloudAndOnnxService.embedQuery('private question');
      expect(fakeOnnx.lastIsQuery, isTrue);

      // Seed a matching 3-dim embedding so RagService reaches retrieval + rewrite
      await repo.saveEmbedding(
        NoteEmbedding(
          noteId: 1,
          chunkIndex: 0,
          chunkText: 'Private note',
          embeddingData: NoteEmbedding.serializeEmbedding([1.0, 0.0, 0.0]),
          modelVersion: EmbeddingService.defaultOnnxEmbeddingModel,
          contentSignature: 'sig',
          noteUpdatedAt: DateTime(2026),
        ),
      );

      final rewrite = _TrackingRewriteService();
      final expand = _TrackingExpandService();
      final noteService = NoteService(
        noteRepository: _StubNoteRepo(),
        folderRepository: _StubFolderRepo(),
        driveService: GoogleDriveService(),
        embeddingService: cloudAndOnnxService,
        customTagService: CustomTagService(customTagRepository: _StubTagRepo()),
      );
      final docResolver = DocumentResolverService(noteService: noteService);
      final onDeviceLlm = LlmClient(provider: LlmProvider.onDevice, apiKey: '');
      final rag = RagService(
        embeddingService: cloudAndOnnxService,
        vectorSearchService: VectorSearchService(repository: repo),
        documentResolverService: docResolver,
        promptBuilderService: PromptBuilderService(documentResolver: docResolver),
        llmClient: LlmClient(provider: LlmProvider.gemini, apiKey: 'fake-cloud-key'),
        queryRewriteService: rewrite,
        multiQueryExpansionService: expand,
        llmClientResolver: () => onDeviceLlm,
      );

      await rag.query('private question');
      await rag.getSourceTitles('private question');
      expect(rewrite.callCount, 0);
      expect(expand.callCount, 0);

      await cloudAndOnnxService.setPreferOnDevice(false);
      expect(cloudAndOnnxService.provider, EmbeddingProvider.gemini);
    });
  });
}

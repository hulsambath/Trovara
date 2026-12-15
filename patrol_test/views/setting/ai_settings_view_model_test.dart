import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
import 'package:trovara/core/services/ai/_providers/onnx_embedding_provider.dart';
import 'package:trovara/core/services/ai/byok_key_store.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/chat_tier_resolver.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/on_device_model_manifest.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/core/services/ai/vector_search_service.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/notes/custom_tag_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';
import 'package:trovara/models/custom_tag.dart';
import 'package:trovara/models/folder.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/models/note_embedding.dart';
import 'package:trovara/core/repository/interfaces/custom_tag_repository.dart';
import 'package:trovara/views/setting/ai/ai_settings_view_model.dart';

import '../../core/test_support.dart';

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};
  @override
  Future<String?> read(String key) async => _data[key];
  @override
  Future<void> write(String key, String value) async => _data[key] = value;
  @override
  Future<void> delete(String key) async => _data.remove(key);
}

class _StubNoteRepo implements INoteRepository {
  final List<Note> _notes = [];
  @override
  Future<void> initialize() async {}
  @override
  List<Note> getActiveNotes() => _notes;
  @override
  List<Note> getActiveNotesForUser(String? userId) => _notes;
  @override
  List<Note> getAllNotes() => _notes;
  @override
  Note? getNoteById(int id) => _notes.where((n) => n.id == id).firstOrNull;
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
      Note(title: title ?? '', contentJson: contentJson ?? '[]');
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
  }) async => Note(title: title ?? '', contentJson: contentJson ?? '[]');
  @override
  Future<void> updateNote(Note note, {bool preserveTimestamps = false}) async {}
  @override
  Future<void> deleteNote(int id) async {}
  @override
  int get totalNotes => _notes.length;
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
  List<CustomTag> getMostUsedTags({int limit = 10}) => [];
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

class _FakeModelService extends OnDeviceModelService {
  bool ready = false;
  bool deleted = false;

  _FakeModelService(Directory dir) : super(docsDirResolver: () async => dir);

  @override
  bool get isReady => ready;

  @override
  Future<ResolvedModelPaths> ensureReady() async {
    ready = true;
    return const ResolvedModelPaths(encoder: '/tmp/e.onnx', tokenizer: '/tmp/t.spm');
  }

  @override
  Future<void> deleteModel() async {
    ready = false;
    deleted = true;
  }
}

class _FakeOnnx extends OnnxEmbeddingProvider {
  _FakeOnnx()
    : super(
        encoderPath: '/tmp/e.onnx',
        tokenizerPath: '/tmp/t.spm',
        embeddingDim: OnDeviceModelManifest.embeddingDim,
      );

  @override
  Future<List<double>?> embed(String text, {required bool isQuery}) async => [0.5, 0.5];

  @override
  Future<void> dispose() async {}
}

void main() {
  group('AiSettingsViewModel', () {
    patrolTest('saves, masks, validates, and clears BYOK key', ($) async {
      await $.tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final store = _MemoryStore();
        final byok = ByokKeyStore(secureStore: store);
        final pro = ProAccessService(secureStore: store);
        final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => byok.hasKey);
        final embRepo = _StubEmbeddingRepo();
        final noteRepo = _StubNoteRepo();
        final tempDir = await Directory.systemTemp.createTemp('ai_vm_test_');
        try {
          final modelService = _FakeModelService(tempDir);
          final embService = EmbeddingService(
            embeddingRepository: embRepo,
            provider: EmbeddingProvider.onnx,
            apiKey: '',
            onnxProvider: _FakeOnnx(),
          );
          final noteService = NoteService(
            noteRepository: noteRepo,
            folderRepository: _StubFolderRepo(),
            driveService: GoogleDriveService(),
            embeddingService: embService,
            customTagService: CustomTagService(customTagRepository: _StubTagRepo()),
          );
          final vm = AiSettingsViewModel(
            tierResolver: resolver,
            byokKeyStore: byok,
            proAccessService: pro,
            onDeviceModelService: modelService,
            embeddingService: embService,
            noteService: noteService,
            vectorSearchService: VectorSearchService(repository: embRepo),
          );

          expect(await vm.saveByokKey('short'), isFalse);
          expect(vm.byokValidationError, isNotNull);

          expect(await vm.saveByokKey('test-byok-key-1234'), isTrue);
          expect(vm.hasByokKey, isTrue);
          expect(vm.maskedByokKey, 'test••••1234');
          expect(vm.activeEngine, ChatEngine.byokCloud);

          // Pro Cloud gated when not unlocked
          expect(await vm.selectEngine(ChatEngine.premiumCloud), isFalse);

          // Switch to On-Device
          expect(await vm.selectEngine(ChatEngine.onDevice), isTrue);
          expect(vm.activeEngine, ChatEngine.onDevice);

          // Clear BYOK key
          await vm.clearByokKey();
          expect(vm.hasByokKey, isFalse);
          expect(vm.maskedByokKey, isNull);
          vm.dispose();
        } finally {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        }
      });
    });

    patrolTest('downloads, deletes model, and reindexes notes', ($) async {
      await $.tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final store = _MemoryStore();
        final byok = ByokKeyStore(secureStore: store);
        final pro = ProAccessService(secureStore: store);
        final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => byok.hasKey);
        final embRepo = _StubEmbeddingRepo();
        final noteRepo = _StubNoteRepo();
        final tempDir = await Directory.systemTemp.createTemp('ai_vm_dl_test_');
        try {
          final modelService = _FakeModelService(tempDir);
          final embService = EmbeddingService(
            embeddingRepository: embRepo,
            provider: EmbeddingProvider.onnx,
            apiKey: '',
            onnxProvider: _FakeOnnx(),
          );
          await embService.initialize();
          final noteService = NoteService(
            noteRepository: noteRepo,
            folderRepository: _StubFolderRepo(),
            driveService: GoogleDriveService(),
            embeddingService: embService,
            customTagService: CustomTagService(customTagRepository: _StubTagRepo()),
          );
          final vm = AiSettingsViewModel(
            tierResolver: resolver,
            byokKeyStore: byok,
            proAccessService: pro,
            onDeviceModelService: modelService,
            embeddingService: embService,
            noteService: noteService,
            vectorSearchService: VectorSearchService(repository: embRepo),
          );

          await vm.downloadModel();
          expect(vm.isModelReady, isTrue);

          await vm.reindexAllNotes();
          expect(vm.modelErrorMessage, isNull);

          await vm.deleteModel();
          expect(modelService.deleted, isTrue);
          expect(vm.isEmbeddingAvailable, isFalse);
          vm.dispose();
        } finally {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        }
      });
    });
  });
}

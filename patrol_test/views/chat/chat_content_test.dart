import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/ai/byok_key_store.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/chat_tier_resolver.dart';
import 'package:trovara/core/services/ai/document_resolver_service.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/llm_client.dart';
import 'package:trovara/core/services/ai/multi_query_expansion_service.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/core/services/ai/prompt_builder_service.dart';
import 'package:trovara/core/services/ai/query_rewrite_service.dart';
import 'package:trovara/core/services/ai/rag_service.dart';
import 'package:trovara/core/services/ai/vector_search_service.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/chat/chat_service.dart';
import 'package:trovara/core/services/chat/chat_source_service.dart';
import 'package:trovara/core/services/notes/custom_tag_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';
import 'package:trovara/core/repository/interfaces/chat_message_repository.dart';
import 'package:trovara/core/repository/interfaces/chat_thread_repository.dart';
import 'package:trovara/core/repository/interfaces/custom_tag_repository.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
import 'package:trovara/models/chat_message.dart';
import 'package:trovara/models/chat_thread.dart';
import 'package:trovara/models/custom_tag.dart';
import 'package:trovara/models/folder.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/models/note_embedding.dart';
import 'package:trovara/views/chat/chat_view.dart';
import 'package:trovara/views/chat/chat_view_model.dart';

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

class _StubEmbeddingRepo implements IEmbeddingRepository {
  @override
  Future<void> initialize() async {}
  @override
  Future<void> saveEmbedding(NoteEmbedding embedding) async {}
  @override
  Future<void> saveEmbeddings(List<NoteEmbedding> embeddings) async {}
  @override
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId) => [];
  @override
  List<NoteEmbedding> getAllEmbeddings() => [];
  @override
  List<({NoteEmbedding embedding, double score})>? searchNearestNeighbors(
    List<double> queryVector, {
    int maxResults = 50,
    Set<int>? allowedNoteIds,
    Set<int>? excludeNoteIds,
  }) => null;
  @override
  Future<void> deleteByNoteId(int noteId) async {}
  @override
  Future<void> deleteAll() async {}
  @override
  int get totalEmbeddings => 0;
  @override
  void dispose() {}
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

class _StubThreadRepo implements IChatThreadRepository {
  @override
  Future<void> initialize() async {}
  @override
  List<ChatThread> getAllThreads({String? userId}) => [];
  @override
  ChatThread? getThreadById(int id) => null;
  @override
  List<ChatThread> getThreadsByNote(int noteId, {String? userId}) => [];
  @override
  List<ChatThread> getGlobalThreads({String? userId}) => [];
  @override
  Future<ChatThread> createThread({required String type, int? noteId, String? title, String? userId}) async =>
      ChatThread(type: type, noteId: noteId, title: title, userId: userId);
  @override
  Future<void> updateThread(ChatThread thread) async {}
  @override
  Future<void> upsertThread(ChatThread thread) async {}
  @override
  Future<void> deleteThread(int id) async {}
  @override
  void addListener(Function() listener) {}
  @override
  void removeListener(Function() listener) {}
  @override
  void dispose() {}
}

class _StubMsgRepo implements IChatMessageRepository {
  @override
  Future<void> initialize() async {}
  @override
  List<ChatMessageEntity> getMessagesForThread(int threadId) => [];
  @override
  List<ChatMessageEntity> getRecentMessagesForThread(int threadId, {int limit = 20}) => [];
  @override
  Future<ChatMessageEntity> createMessage(ChatMessageEntity message) async => message;
  @override
  Future<void> updateMessage(ChatMessageEntity message) async {}
  @override
  Future<void> upsertMessage(ChatMessageEntity message) async {}
  @override
  Future<void> deleteMessagesForThread(int threadId) async {}
  @override
  Future<void> deleteMessage(int id) async {}
  @override
  void addListener(Function() listener) {}
  @override
  void removeListener(Function() listener) {}
  @override
  void dispose() {}
}

ChatViewModel _buildVm({
  required ChatTierResolver resolver,
  required ByokKeyStore byok,
  required bool available,
}) {
  final embRepo = _StubEmbeddingRepo();
  final embService = EmbeddingService(embeddingRepository: embRepo, provider: EmbeddingProvider.onnx, apiKey: '');
  final noteService = NoteService(
    noteRepository: _StubNoteRepo(),
    folderRepository: _StubFolderRepo(),
    driveService: GoogleDriveService(),
    embeddingService: embService,
    customTagService: CustomTagService(customTagRepository: _StubTagRepo()),
  );
  final llm = LlmClient(provider: LlmProvider.onDevice, apiKey: '');
  final rag = _TestRagService(
    available: available,
    embeddingService: embService,
    vectorSearchService: VectorSearchService(repository: embRepo),
    documentResolverService: DocumentResolverService(noteService: noteService),
    promptBuilderService: PromptBuilderService(documentResolver: DocumentResolverService(noteService: noteService)),
    llmClient: llm,
    queryRewriteService: QueryRewriteService(llmClient: llm),
    multiQueryExpansionService: MultiQueryExpansionService(llmClient: llm),
  );
  return ChatViewModel(
    ragService: rag,
    chatService: ChatService(threadRepository: _StubThreadRepo(), messageRepository: _StubMsgRepo()),
    chatSourceService: ChatSourceService(noteService: noteService),
    tierResolver: resolver,
    byokKeyStore: byok,
    onDeviceModelService: OnDeviceModelService(),
    embeddingService: embService,
    currentUserIdProvider: () => null,
  );
}

class _TestRagService extends RagService {
  final bool _available;
  _TestRagService({
    required bool available,
    required super.embeddingService,
    required super.vectorSearchService,
    required super.documentResolverService,
    required super.promptBuilderService,
    required super.llmClient,
    required super.queryRewriteService,
    required super.multiQueryExpansionService,
  }) : _available = available;

  @override
  bool get isAvailable => _available;
}

void main() {
  group('ChatContent UI states', () {
    patrolTest('onDevice unavailable shows download button and never API key prompt', ($) async {
      SharedPreferences.setMockInitialValues({});
      final store = _MemoryStore();
      final byok = ByokKeyStore(secureStore: store);
      final pro = ProAccessService(secureStore: store);
      final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => byok.hasKey);
      final vm = _buildVm(resolver: resolver, byok: byok, available: false);

      await $.tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ChatViewModel>.value(
            value: vm,
            child: Consumer<ChatViewModel>(builder: (context, viewModel, _) => ChatContentWidget(viewModel)),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('chat-download-model-button')), findsOneWidget);
      expect(find.textContaining('API key'), findsNothing);
      vm.dispose();
    });

    patrolTest('byokCloud without key shows AI & Models settings button', ($) async {
      SharedPreferences.setMockInitialValues({});
      final store = _MemoryStore();
      final byok = ByokKeyStore(secureStore: store);
      final pro = ProAccessService(secureStore: store);
      final resolver = _FakeByokResolver(proAccess: pro, hasByokKey: () => byok.hasKey);
      final vm = _buildVm(resolver: resolver, byok: byok, available: false);

      await $.tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ChatViewModel>.value(
            value: vm,
            child: Consumer<ChatViewModel>(builder: (context, viewModel, _) => ChatContentWidget(viewModel)),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('chat-open-ai-settings-button')), findsOneWidget);
      vm.dispose();
    });

    patrolTest('bottom nav spacing is only added when embedded == true', ($) async {
      SharedPreferences.setMockInitialValues({});
      final store = _MemoryStore();
      final byok = ByokKeyStore(secureStore: store);
      final pro = ProAccessService(secureStore: store);
      final resolver = ChatTierResolver(proAccess: pro, hasByokKey: () => byok.hasKey);
      final vm = _buildVm(resolver: resolver, byok: byok, available: true);

      await $.tester.pumpWidget(
        MaterialApp(
          home: ChatContentWidget(vm, embedded: false),
        ),
      );
      expect(find.byKey(const ValueKey('chat-embedded-bottom-spacer')), findsNothing);

      await $.tester.pumpWidget(
        MaterialApp(
          home: ChatContentWidget(vm, embedded: true),
        ),
      );
      expect(find.byKey(const ValueKey('chat-embedded-bottom-spacer')), findsOneWidget);
      vm.dispose();
    });
  });
}

class _FakeByokResolver extends ChatTierResolver {
  _FakeByokResolver({required super.proAccess, required super.hasByokKey});
  @override
  ChatEngine resolveEngine() => ChatEngine.byokCloud;
}

class ChatContentWidget extends StatelessWidget {
  const ChatContentWidget(this.viewModel, {super.key, this.embedded = false});
  final ChatViewModel viewModel;
  final bool embedded;

  @override
  Widget build(BuildContext context) => ChatView(embedded: embedded, viewModelOverride: viewModel);
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:trovara/core/di/ai_service_module.dart';
import 'package:trovara/core/repository/base/objectbox_store_manager.dart';
import 'package:trovara/core/repository/implementations/objectbox_chat_message_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_chat_thread_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_custom_tag_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_embedding_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_folder_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_graph_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_note_repository.dart';
import 'package:trovara/core/repository/implementations/objectbox_project_bundle_repository.dart';
import 'package:trovara/core/repository/interfaces/chat_message_repository.dart';
import 'package:trovara/core/repository/interfaces/chat_thread_repository.dart';
import 'package:trovara/core/repository/interfaces/custom_tag_repository.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/igraph_repository.dart';
import 'package:trovara/core/repository/interfaces/iproject_bundle_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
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
import 'package:trovara/core/services/ai/retrieval_depth.dart';
import 'package:trovara/core/services/ai/vector_search_service.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/billing/android_play_billing_service.dart';
import 'package:trovara/core/services/billing/i_billing_service.dart';
import 'package:trovara/core/services/billing/ios_storekit_billing_service.dart';
import 'package:trovara/core/services/billing/stub_billing_service.dart';
import 'package:trovara/core/services/chat/chat_drive_sync_service.dart';
import 'package:trovara/core/services/chat/chat_service.dart';
import 'package:trovara/core/services/chat/chat_source_service.dart';
import 'package:trovara/core/services/export/export_service.dart';
import 'package:trovara/core/services/graph/citation_extractor_service.dart';
import 'package:trovara/core/services/graph/knowledge_graph_service.dart';
import 'package:trovara/core/services/graph/similarity_matcher_service.dart';
import 'package:trovara/core/services/graph/structure_analyzer_service.dart';
import 'package:trovara/core/services/notes/custom_tag_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';
import 'package:trovara/core/services/quiz/quiz_generator_service.dart';
import 'package:trovara/core/services/sync/google_drive_sync_service.dart';
import 'package:trovara/core/storage/flutter_secure_key_value_store.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

/// Service Locator for dependency injection.
///
/// Follows Dependency Inversion Principle — provides abstractions, not concrete implementations.
class ServiceLocator {
  static final ServiceLocator _instance = ServiceLocator._internal();
  factory ServiceLocator() => _instance;
  ServiceLocator._internal();

  final AiServiceModule _ai = AiServiceModule();

  INoteRepository? _noteRepository;
  IFolderRepository? _folderRepository;
  ICustomTagRepository? _customTagRepository;
  IEmbeddingRepository? _embeddingRepository;
  NoteService? _noteService;
  CustomTagService? _customTagService;
  GoogleDriveService? _googleDriveService;
  GoogleDriveSyncService? _googleDriveSyncService;
  IChatThreadRepository? _chatThreadRepository;
  IChatMessageRepository? _chatMessageRepository;
  ChatService? _chatService;
  ChatDriveSyncService? _chatDriveSyncService;
  ChatSourceService? _chatSourceService;
  IGraphRepository? _graphRepository;
  KnowledgeGraphService? _knowledgeGraphService;
  CitationExtractorService? _citationExtractorService;
  SimilarityMatcherService? _similarityMatcherService;
  StructureAnalyzerService? _structureAnalyzerService;
  ExportService? _exportService;
  IProjectBundleRepository? _projectBundleRepository;
  ProAccessService? _proAccessService;
  QuizGeneratorService? _quizGeneratorService;
  IBillingService? _billingService;
  SecureKeyValueStore? _secureKeyValueStore;

  INoteRepository get noteRepository => _noteRepository ??= ObjectBoxNoteRepository();
  IFolderRepository get folderRepository => _folderRepository ??= ObjectBoxFolderRepository();
  ICustomTagRepository get customTagRepository => _customTagRepository ??= ObjectBoxCustomTagRepository();
  IEmbeddingRepository get embeddingRepository => _embeddingRepository ??= ObjectBoxEmbeddingRepository();

  OnDeviceModelService get onDeviceModelService => _ai.onDeviceModelService;
  EmbeddingService get embeddingService => _ai.embeddingService(embeddingRepository);
  VectorSearchService get vectorSearchService => _ai.vectorSearchService(
    embeddingRepository: embeddingRepository,
    noteRepository: noteRepository,
    googleDriveService: googleDriveService,
  );
  DocumentResolverService get documentResolverService => _ai.documentResolverService(noteService);
  PromptBuilderService get promptBuilderService => _ai.promptBuilderService(noteService);
  LlmClient get llmClient => _ai.llmClient;
  LlmClient get rewriteLlmClient => _ai.rewriteLlmClient;
  QueryRewriteService get queryRewriteService => _ai.queryRewriteService;
  MultiQueryExpansionService get multiQueryExpansionService => _ai.multiQueryExpansionService;
  ByokKeyStore get byokKeyStore => _ai.byokKeyStore(secureKeyValueStore);
  ChatTierResolver get chatTierResolver =>
      _ai.chatTierResolver(proAccess: proAccessService, secureStore: secureKeyValueStore);
  RetrievalDepth get activeRetrievalDepth =>
      _ai.activeRetrievalDepth(proAccess: proAccessService, secureStore: secureKeyValueStore);

  LlmClient chatLlmClientForEngine(ChatEngine engine) =>
      _ai.chatLlmClientForEngine(engine, secureStore: secureKeyValueStore);

  RagService get ragService => _ai.ragService(
    embeddingRepository: embeddingRepository,
    noteRepository: noteRepository,
    googleDriveService: googleDriveService,
    noteService: noteService,
    proAccess: proAccessService,
    secureStore: secureKeyValueStore,
  );

  NoteService get noteService => _noteService ??= NoteService(
    noteRepository: noteRepository,
    folderRepository: folderRepository,
    driveService: googleDriveService,
    embeddingService: embeddingService,
    customTagService: customTagService,
  );

  CustomTagService get customTagService =>
      _customTagService ??= CustomTagService(customTagRepository: customTagRepository);
  GoogleDriveService get googleDriveService => _googleDriveService ??= GoogleDriveService();
  GoogleDriveSyncService get googleDriveSyncService => _googleDriveSyncService ??= GoogleDriveSyncService();
  IChatThreadRepository get chatThreadRepository => _chatThreadRepository ??= ObjectBoxChatThreadRepository();
  IChatMessageRepository get chatMessageRepository => _chatMessageRepository ??= ObjectBoxChatMessageRepository();
  ChatService get chatService =>
      _chatService ??= ChatService(threadRepository: chatThreadRepository, messageRepository: chatMessageRepository);
  ChatDriveSyncService get chatDriveSyncService => _chatDriveSyncService ??= ChatDriveSyncService();
  ChatSourceService get chatSourceService => _chatSourceService ??= ChatSourceService(noteService: noteService);
  IGraphRepository get graphRepository => _graphRepository ??= ObjectBoxGraphRepository(ObjectBoxStoreManager());
  KnowledgeGraphService get knowledgeGraphService => _knowledgeGraphService ??= KnowledgeGraphService(
    graphRepository: graphRepository,
    embeddingService: embeddingService,
    embeddingRepository: embeddingRepository,
  );
  CitationExtractorService get citationExtractorService => _citationExtractorService ??= CitationExtractorService();
  SimilarityMatcherService get similarityMatcherService => _similarityMatcherService ??= SimilarityMatcherService();
  StructureAnalyzerService get structureAnalyzerService =>
      _structureAnalyzerService ??= StructureAnalyzerService(graphRepository);
  ExportService get exportService => _exportService ??= ExportService();
  IProjectBundleRepository get projectBundleRepository =>
      _projectBundleRepository ??= ObjectBoxProjectBundleRepository(ObjectBoxStoreManager());

  ProAccessService get proAccessService =>
      _proAccessService ??= ProAccessService(secureStore: secureKeyValueStore, billingService: billingService);

  IBillingService get billingService => _billingService ??= Platform.isAndroid
      ? AndroidPlayBillingService()
      : Platform.isIOS
      ? IosStorekitBillingService()
      : const StubBillingService();

  SecureKeyValueStore get secureKeyValueStore => _secureKeyValueStore ??= FlutterSecureKeyValueStore();

  /// Overrides [secureKeyValueStore] in tests so headless test suites do not invoke platform channels.
  @visibleForTesting
  void setSecureKeyValueStoreForTest(SecureKeyValueStore store) {
    _secureKeyValueStore = store;
    _proAccessService = null;
    _ai.resetSecureDependencies();
  }

  QuizGeneratorService get quizGeneratorService =>
      _quizGeneratorService ??= QuizGeneratorService(ragService: ragService, llmClient: llmClient);

  /// Initialize all services.
  Future<void> initialize() async {
    await noteService.initialize();
    await customTagService.initialize();
    await embeddingService.initialize();
    await llmClient.initialize();
    await rewriteLlmClient.initialize();
    await chatService.initialize();
    await proAccessService.initialize();
    await byokKeyStore.load();
    await chatTierResolver.loadPreference();
    await embeddingService.setPreferOnDevice(chatTierResolver.resolveEngine() == ChatEngine.onDevice);
  }

  /// Dispose all services.
  void dispose() {
    _chatService?.dispose();
    _noteService?.dispose();
    _noteRepository?.dispose();
    _folderRepository?.dispose();
    _embeddingRepository?.dispose();
    _googleDriveService = null;
    _googleDriveSyncService = null;
    _chatDriveSyncService = null;
    _chatSourceService = null;

    ObjectBoxStoreManager().close();

    _chatService = null;
    _chatThreadRepository = null;
    _chatMessageRepository = null;
    _noteService = null;
    _noteRepository = null;
    _folderRepository = null;
    _embeddingRepository = null;
    _secureKeyValueStore = null;
    _proAccessService?.dispose();
    _proAccessService = null;
    _billingService = null;
    _quizGeneratorService = null;
    _ai.dispose();
  }
}

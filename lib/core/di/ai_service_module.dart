import 'package:trovara/constants/config_constants.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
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
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

/// DI module for Trovara's AI, RAG, embedding, and tiered chat services.
///
/// Extracted from `ServiceLocator` to keep both files under 300 LOC.
class AiServiceModule {
  OnDeviceModelService? _onDeviceModelService;
  EmbeddingService? _embeddingService;
  VectorSearchService? _vectorSearchService;
  DocumentResolverService? _documentResolverService;
  PromptBuilderService? _promptBuilderService;
  LlmClient? _llmClient;
  LlmClient? _rewriteLlmClient;
  LlmClient? _byokLlmClient;
  String? _byokLlmClientKey;
  LlmClient? _onDeviceLlmClient;
  QueryRewriteService? _queryRewriteService;
  MultiQueryExpansionService? _multiQueryExpansionService;
  RagService? _ragService;
  ByokKeyStore? _byokKeyStore;
  ChatTierResolver? _chatTierResolver;

  OnDeviceModelService get onDeviceModelService => _onDeviceModelService ??= OnDeviceModelService();

  EmbeddingService embeddingService(IEmbeddingRepository embeddingRepository) {
    if (_embeddingService == null) {
      if (ConfigConstants.geminiApiKey.isNotEmpty) {
        _embeddingService = EmbeddingService(
          embeddingRepository: embeddingRepository,
          provider: EmbeddingProvider.gemini,
          apiKey: ConfigConstants.geminiApiKey,
          modelName: EmbeddingService.defaultGeminiEmbeddingModel,
        );
      } else if (ConfigConstants.openAiApiKey.isNotEmpty) {
        _embeddingService = EmbeddingService(
          embeddingRepository: embeddingRepository,
          provider: EmbeddingProvider.openAiCompatible,
          baseUrl: 'https://api.openai.com/v1',
          apiKey: ConfigConstants.openAiApiKey,
          modelName: ConfigConstants.openAiEmbeddingModel,
        );
      } else if (ConfigConstants.openRouterApiKey.isNotEmpty) {
        _embeddingService = EmbeddingService(
          embeddingRepository: embeddingRepository,
          provider: EmbeddingProvider.openAiCompatible,
          apiKey: ConfigConstants.openRouterApiKey,
          modelName: ConfigConstants.openRouterEmbeddingModel,
          siteUrl: ConfigConstants.openRouterSiteUrl,
          appName: ConfigConstants.openRouterAppName,
        );
      } else {
        _embeddingService = EmbeddingService(
          embeddingRepository: embeddingRepository,
          provider: EmbeddingProvider.onnx,
          apiKey: '',
          modelName: EmbeddingService.defaultOnnxEmbeddingModel,
          onDeviceModelService: onDeviceModelService,
        );
      }
    }
    return _embeddingService!;
  }

  VectorSearchService vectorSearchService({
    required IEmbeddingRepository embeddingRepository,
    required INoteRepository noteRepository,
    required GoogleDriveService googleDriveService,
  }) {
    _vectorSearchService ??= VectorSearchService(
      repository: embeddingRepository,
      allowedNoteIdsProvider: () =>
          noteRepository.getActiveNotesForUser(googleDriveService.currentUser?.id).map((n) => n.id).toSet(),
    );
    return _vectorSearchService!;
  }

  DocumentResolverService documentResolverService(NoteService noteService) =>
      _documentResolverService ??= DocumentResolverService(noteService: noteService);

  PromptBuilderService promptBuilderService(NoteService noteService) =>
      _promptBuilderService ??= PromptBuilderService(documentResolver: documentResolverService(noteService));

  LlmClient get llmClient {
    if (_llmClient == null) {
      if (ConfigConstants.geminiApiKey.isNotEmpty) {
        _llmClient = LlmClient(
          provider: LlmProvider.gemini,
          apiKey: ConfigConstants.geminiApiKey,
          modelName: LlmClient.defaultGeminiModel,
        );
      } else if (ConfigConstants.openAiApiKey.isNotEmpty) {
        _llmClient = LlmClient(
          provider: LlmProvider.openAiCompatible,
          baseUrl: 'https://api.openai.com/v1',
          apiKey: ConfigConstants.openAiApiKey,
          modelName: 'gpt-4o-mini',
        );
      } else {
        _llmClient = LlmClient(
          provider: LlmProvider.openAiCompatible,
          apiKey: ConfigConstants.openRouterApiKey,
          modelName: ConfigConstants.openRouterModel,
          siteUrl: ConfigConstants.openRouterSiteUrl,
          appName: ConfigConstants.openRouterAppName,
        );
      }
    }
    return _llmClient!;
  }

  LlmClient get rewriteLlmClient {
    if (_rewriteLlmClient == null) {
      if (ConfigConstants.geminiApiKey.isNotEmpty) {
        _rewriteLlmClient = LlmClient(
          provider: LlmProvider.gemini,
          apiKey: ConfigConstants.geminiApiKey,
          modelName: LlmClient.defaultGeminiModel,
          temperature: 0.0,
          topP: 1.0,
          maxOutputTokens: 256,
        );
      } else if (ConfigConstants.openAiApiKey.isNotEmpty) {
        _rewriteLlmClient = LlmClient(
          provider: LlmProvider.openAiCompatible,
          baseUrl: 'https://api.openai.com/v1',
          apiKey: ConfigConstants.openAiApiKey,
          modelName: 'gpt-4o-mini',
          temperature: 0.0,
          topP: 1.0,
          maxOutputTokens: 256,
        );
      } else {
        _rewriteLlmClient = LlmClient(
          provider: LlmProvider.openAiCompatible,
          apiKey: ConfigConstants.openRouterApiKey,
          modelName: ConfigConstants.openRouterModel,
          siteUrl: ConfigConstants.openRouterSiteUrl,
          appName: ConfigConstants.openRouterAppName,
          temperature: 0.0,
          topP: 1.0,
          maxOutputTokens: 256,
        );
      }
    }
    return _rewriteLlmClient!;
  }

  QueryRewriteService get queryRewriteService =>
      _queryRewriteService ??= QueryRewriteService(llmClient: rewriteLlmClient);

  MultiQueryExpansionService get multiQueryExpansionService =>
      _multiQueryExpansionService ??= MultiQueryExpansionService(llmClient: rewriteLlmClient);

  ByokKeyStore byokKeyStore(SecureKeyValueStore secureStore) =>
      _byokKeyStore ??= ByokKeyStore(secureStore: secureStore);

  ChatTierResolver chatTierResolver({required ProAccessService proAccess, required SecureKeyValueStore secureStore}) {
    if (_chatTierResolver == null) {
      _chatTierResolver = ChatTierResolver(proAccess: proAccess, hasByokKey: () => byokKeyStore(secureStore).hasKey);
      _chatTierResolver!.addListener(() {
        _embeddingService?.setPreferOnDevice(_chatTierResolver!.resolveEngine() == ChatEngine.onDevice);
      });
    }
    return _chatTierResolver!;
  }

  RetrievalDepth activeRetrievalDepth({
    required ProAccessService proAccess,
    required SecureKeyValueStore secureStore,
  }) => RetrievalDepth.forTier(chatTierResolver(proAccess: proAccess, secureStore: secureStore).resolveTier());

  LlmClient chatLlmClientForEngine(ChatEngine engine, {required SecureKeyValueStore secureStore}) {
    switch (engine) {
      case ChatEngine.premiumCloud:
        return llmClient;
      case ChatEngine.byokCloud:
        final key = byokKeyStore(secureStore).key ?? '';
        if (_byokLlmClient == null || _byokLlmClientKey != key) {
          _byokLlmClientKey = key;
          _byokLlmClient = LlmClient(
            provider: LlmProvider.gemini,
            apiKey: key,
            modelName: LlmClient.defaultGeminiModel,
          );
        }
        return _byokLlmClient!;
      case ChatEngine.onDevice:
        return _onDeviceLlmClient ??= LlmClient(provider: LlmProvider.onDevice, apiKey: '');
    }
  }

  RagService ragService({
    required IEmbeddingRepository embeddingRepository,
    required INoteRepository noteRepository,
    required GoogleDriveService googleDriveService,
    required NoteService noteService,
    required ProAccessService proAccess,
    required SecureKeyValueStore secureStore,
  }) => _ragService ??= RagService(
    embeddingService: embeddingService(embeddingRepository),
    vectorSearchService: vectorSearchService(
      embeddingRepository: embeddingRepository,
      noteRepository: noteRepository,
      googleDriveService: googleDriveService,
    ),
    documentResolverService: documentResolverService(noteService),
    promptBuilderService: promptBuilderService(noteService),
    llmClient: llmClient,
    queryRewriteService: queryRewriteService,
    multiQueryExpansionService: multiQueryExpansionService,
    llmClientResolver: () => chatLlmClientForEngine(
      chatTierResolver(proAccess: proAccess, secureStore: secureStore).resolveEngine(),
      secureStore: secureStore,
    ),
  );

  void resetSecureDependencies() {
    _byokKeyStore = null;
    _chatTierResolver = null;
    _byokLlmClient = null;
    _byokLlmClientKey = null;
  }

  void dispose() {
    _onDeviceModelService?.dispose();
    _onDeviceModelService = null;
    _embeddingService = null;
    _vectorSearchService = null;
    _documentResolverService = null;
    _promptBuilderService = null;
    _llmClient = null;
    _rewriteLlmClient = null;
    _byokLlmClient = null;
    _byokLlmClientKey = null;
    _onDeviceLlmClient = null;
    _queryRewriteService = null;
    _multiQueryExpansionService = null;
    _ragService = null;
    _byokKeyStore = null;
    _chatTierResolver = null;
  }
}

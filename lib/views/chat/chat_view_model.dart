import 'dart:async';

import 'package:logger/logger.dart';
import 'package:trovara/core/base/base_view_model.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/ai/byok_key_store.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/chat_tier_resolver.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/core/services/ai/rag_chat_memory.dart';
import 'package:trovara/core/services/ai/rag_service.dart';
import 'package:trovara/core/services/ai/retrieval_depth.dart';
import 'package:trovara/core/services/chat/chat_service.dart';
import 'package:trovara/core/services/chat/chat_source_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/models/chat_message.dart';
import 'package:trovara/models/chat_source_note.dart';
import 'package:trovara/models/chat_thread.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/views/chat/chat_message_mapper.dart';

/// ViewModel for the Chat UI with auto-save history.
class ChatViewModel extends BaseViewModel {
  final RagService _ragService;
  final ChatService _chatService;
  final ChatSourceService _chatSourceService;
  final ChatTierResolver _tierResolver;
  final ByokKeyStore _byokKeyStore;
  final OnDeviceModelService _onDeviceModelService;
  final EmbeddingService _embeddingService;
  final NoteService _noteService;
  final RetrievalDepth Function()? _retrievalDepthProvider;
  final String? Function() _currentUserIdProvider;
  final Logger _logger;

  /// Active chat quality tier (drives the tier badge + upgrade nudge).
  ChatTier get chatTier => _tierResolver.resolveTier();

  /// Active generation engine (drives the compact status pill in the chat app bar).
  ChatEngine get chatEngine => _tierResolver.resolveEngine();

  ChatViewModel({
    RagService? ragService,
    ChatService? chatService,
    ChatSourceService? chatSourceService,
    ChatTierResolver? tierResolver,
    ByokKeyStore? byokKeyStore,
    OnDeviceModelService? onDeviceModelService,
    EmbeddingService? embeddingService,
    NoteService? noteService,
    RetrievalDepth Function()? retrievalDepthProvider,
    String? Function()? currentUserIdProvider,
    Logger? logger,
  }) : _ragService = ragService ?? ServiceLocator().ragService,
       _chatService = chatService ?? ServiceLocator().chatService,
       _chatSourceService = chatSourceService ?? ServiceLocator().chatSourceService,
       _tierResolver = tierResolver ?? ServiceLocator().chatTierResolver,
       _byokKeyStore = byokKeyStore ?? ServiceLocator().byokKeyStore,
       _onDeviceModelService = onDeviceModelService ?? ServiceLocator().onDeviceModelService,
       _embeddingService = embeddingService ?? ServiceLocator().embeddingService,
       _noteService = noteService ?? ServiceLocator().noteService,
       _retrievalDepthProvider = retrievalDepthProvider,
       _currentUserIdProvider = currentUserIdProvider ?? (() => ServiceLocator().googleDriveService.currentUser?.id),
       _logger = logger ?? Logger() {
    _tierResolver.addListener(_onTierChanged);
  }

  void _onTierChanged() => notifyListeners();

  @override
  void dispose() {
    _tierResolver.removeListener(_onTierChanged);
    super.dispose();
  }

  String? get _currentUserId => _currentUserIdProvider();

  /// In-memory message list for the UI (includes transient loading states).
  final List<ChatMessage> _messages = [];

  /// The currently active thread. Null when no conversation has been started.
  ChatThread? _currentThread;

  bool _isProcessing = false;
  bool _isDownloadingModel = false;
  bool _isIndexingNotes = false;
  double _modelDownloadProgress = 0.0;
  String? _modelDownloadError;

  static const List<String> suggestedQuestions = [
    'What have I been writing about this week?',
    'What activities made me happiest recently?',
    'Summarize my morning routines',
    'What goals have I mentioned in my notes?',
  ];

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isProcessing => _isProcessing;
  bool get isAvailable => _ragService.isAvailable;
  bool get hasMessages => _messages.isNotEmpty;
  ChatThread? get currentThread => _currentThread;
  bool get hasByokKey => _byokKeyStore.hasKey;
  bool get isOnDeviceModelReady => _onDeviceModelService.isReady;
  bool get isEmbeddingAvailable => _embeddingService.isAvailable;
  String get onDeviceModelSizeLabel => OnDeviceModelService.approxSizeLabel;
  bool get isDownloadingModel => _isDownloadingModel;
  bool get isIndexingNotes => _isIndexingNotes;
  double get modelDownloadProgress => _modelDownloadProgress;
  String? get modelDownloadError => _modelDownloadError;

  Future<void> downloadOnDeviceModel() async {
    if (_isDownloadingModel) return;
    _isDownloadingModel = true;
    _modelDownloadProgress = 0.0;
    _modelDownloadError = null;
    notifyListeners();
    StreamSubscription<DownloadProgress>? sub;
    try {
      sub = _onDeviceModelService.progressStream.listen((p) {
        _modelDownloadProgress = p.fraction;
        notifyListeners();
      });
      if (_tierResolver.resolveEngine() == ChatEngine.onDevice) {
        await _embeddingService.setPreferOnDevice(true);
      }
      final paths = await _onDeviceModelService.ensureReady();
      await _embeddingService.activateOnnx(paths);
      _isIndexingNotes = true;
      notifyListeners();
      await _embeddingService.processPendingEmbeddings();
      await _embeddingService.reembedStaleNotes(_noteService.notesForUser(_currentUserId));
    } catch (e) {
      _modelDownloadError = '$e';
    } finally {
      await sub?.cancel();
      _isDownloadingModel = false;
      _isIndexingNotes = false;
      notifyListeners();
    }
  }

  Future<void> switchToOnDevice() async {
    await _tierResolver.setPreferredEngine(ChatEngine.onDevice);
    await _embeddingService.setPreferOnDevice(true);
  }

  /// Load an existing thread and restore its messages into the UI.
  Future<void> loadThread(ChatThread thread) async {
    if (thread.userId != _currentUserId) {
      _logger.w('Chat action: blocked loading thread ${thread.id} owned by another account');
      return;
    }
    _currentThread = thread;
    _messages.clear();
    for (final entity in _chatService.getMessagesForThread(thread.id)) {
      _messages.add(_entityToUiMessage(entity));
    }
    notifyListeners();
  }

  void startNewChat() {
    _currentThread = null;
    _messages.clear();
    notifyListeners();
  }

  Future<ChatThread> _ensureThread() async =>
      _currentThread ??= await _chatService.startGlobalThread(title: null, userId: _currentUserId);

  /// Send a user question, persist it, stream the AI response, and persist that too.
  Future<void> sendMessage(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty || _isProcessing) {
      _logger.d('Chat action: send message ignored (empty=${trimmed.isEmpty}, processing=$_isProcessing)');
      return;
    }

    final thread = await _ensureThread();
    _logger.d('Chat action: send message (thread=${thread.id}, length=${trimmed.length})');

    // Persist user message
    await _chatService.addUserMessage(thread, trimmed);

    // Auto-set thread title from first user message (ChatGPT behavior)
    if (thread.title == null || thread.title == 'New chat') {
      final title = trimmed.length > 50 ? '${trimmed.substring(0, 50)}...' : trimmed;
      thread.title = title;
      await _chatService.updateThread(thread);
    }

    // Add user message to UI
    final userMessage = ChatMessage(id: _generateId(), content: trimmed, isUser: true);
    _messages.add(userMessage);

    // Add AI loading placeholder to UI
    final aiMessageId = _generateId();
    _messages.add(ChatMessage(id: aiMessageId, content: '', isUser: false, isLoading: true));

    _isProcessing = true;
    notifyListeners();

    final priorEntities = _chatService.getMessagesForThread(thread.id);
    final priorTurns = priorEntities.length <= 1
        ? const <RagChatTurn>[]
        : RagChatMemory.turnsFromEntities(priorEntities.sublist(0, priorEntities.length - 1));

    // Stream the AI response
    final buffer = StringBuffer();
    List<ChatSourceNote> sources = [];
    List<Note> retrievedSourceNotes = const [];
    bool isError = false;

    try {
      await for (final chunk in _ragService.queryStream(
        trimmed,
        priorTurns: priorTurns,
        depth: _retrievalDepthProvider?.call() ?? RetrievalDepth.forTier(_tierResolver.resolveTier()),
        onRetrievalComplete: (_, notes) => retrievedSourceNotes = notes,
      )) {
        buffer.write(chunk);
        _updateMessage(aiMessageId, content: buffer.toString());
      }

      ChatMessageMapper.logSourceDebug(_logger, retrievedSourceNotes);
      final sourceNotes = _chatSourceService.buildSourceNotes(retrievedSourceNotes, _currentThread?.noteId);
      sources = sourceNotes;
      _updateMessage(aiMessageId, content: buffer.toString(), sourceNotes: sourceNotes, isLoading: false);

      _logger.i('Chat response complete: ${buffer.length} chars, ${sourceNotes.length} sources');
    } on RagQueryException catch (e) {
      isError = ChatMessageMapper.shouldMarkRagMessageAsError(e.message);
      buffer.clear();
      buffer.write(e.message);
      _updateMessage(aiMessageId, content: e.message, isLoading: false, isError: isError);

      if (isError) {
        _logger.e('Chat streaming error: $e');
      } else {
        _logger.i('Chat completed with no results: ${e.message}');
      }
    } catch (e) {
      isError = true;
      buffer.clear();
      buffer.write('Sorry, something went wrong. Please try again.');
      _updateMessage(aiMessageId, content: buffer.toString(), isLoading: false, isError: true);
      _logger.e('Chat streaming error: $e');
    }

    // Persist assistant message (including errors so user sees them in history)
    await _chatService.addAssistantMessage(thread, buffer.toString(), sourceNotes: sources);

    _isProcessing = false;
    notifyListeners();
  }

  /// Clear the current conversation and start fresh.
  /// The old thread remains in history (accessible from the drawer).
  void clearConversation() {
    _logger.d('Chat action: clear conversation (currentThread=${_currentThread?.id})');
    _currentThread = null;
    _messages.clear();
    notifyListeners();
  }

  /// Delete a thread from history entirely.
  Future<void> deleteThread(int threadId) async {
    _logger.d('Chat action: delete thread $threadId');
    await _chatService.deleteThread(threadId);

    if (_currentThread?.id == threadId) {
      _currentThread = null;
      _messages.clear();
    }

    notifyListeners();
  }

  ChatMessage _entityToUiMessage(ChatMessageEntity entity) =>
      ChatMessageMapper.entityToUiMessage(entity, _chatSourceService, _currentThread?.noteId);

  void _updateMessage(String id, {String? content, List<ChatSourceNote>? sourceNotes, bool? isLoading, bool? isError}) {
    final index = _messages.indexWhere((m) => m.id == id);
    if (index != -1) {
      _messages[index] = _messages[index].copyWith(
        content: content,
        sourceNotes: sourceNotes,
        isLoading: isLoading,
        isError: isError,
      );
      notifyListeners();
    }
  }

  String _generateId() => DateTime.now().microsecondsSinceEpoch.toString();
}

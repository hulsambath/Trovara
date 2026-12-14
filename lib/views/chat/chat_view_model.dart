import 'dart:async';

import 'package:logger/logger.dart';
import 'package:trovara/core/base/base_view_model.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/chat_tier_resolver.dart';
import 'package:trovara/core/services/ai/rag_chat_memory.dart';
import 'package:trovara/core/services/ai/rag_service.dart';
import 'package:trovara/core/services/chat/chat_service.dart';
import 'package:trovara/core/services/chat/chat_source_service.dart';
import 'package:trovara/models/chat_message.dart';
import 'package:trovara/models/chat_source_note.dart';
import 'package:trovara/models/chat_thread.dart';
import 'package:trovara/models/note.dart';

/// ViewModel for the Chat UI with auto-save history (ChatGPT architecture).
///
/// Each conversation maps to a [ChatThread] in the database. Messages are
/// persisted to ObjectBox immediately as they are sent/received so history
/// survives app restarts and syncs to Google Drive.
///
/// Architecture:
/// ```
/// ChatView  ←→  ChatViewModel  ←→  ChatService (persistence)
///                                  ←→  RagService  (AI answers)
/// ```
class ChatViewModel extends BaseViewModel {
  final RagService _ragService;
  final ChatService _chatService;
  final ChatSourceService _chatSourceService;
  final ChatTierResolver _tierResolver = ServiceLocator().chatTierResolver;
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
    String? Function()? currentUserIdProvider,
    Logger? logger,
  }) : _ragService = ragService ?? ServiceLocator().ragService,
       _chatService = chatService ?? ServiceLocator().chatService,
       _chatSourceService = chatSourceService ?? ServiceLocator().chatSourceService,
       _currentUserIdProvider = currentUserIdProvider ?? (() => ServiceLocator().googleDriveService.currentUser?.id),
       _logger = logger ?? Logger();

  String? get _currentUserId => _currentUserIdProvider();

  // ═══════════════════════════════════════════════════════════════════════════
  //  State
  // ═══════════════════════════════════════════════════════════════════════════

  /// In-memory message list for the UI (includes transient loading states).
  final List<ChatMessage> _messages = [];

  /// The currently active thread. Null when no conversation has been started.
  ChatThread? _currentThread;

  bool _isProcessing = false;

  /// Suggested questions shown when the chat is empty.
  static const List<String> suggestedQuestions = [
    'What have I been writing about this week?',
    'What activities made me happiest recently?',
    'Summarize my morning routines',
    'What goals have I mentioned in my notes?',
  ];

  // ═══════════════════════════════════════════════════════════════════════════
  //  Public getters
  // ═══════════════════════════════════════════════════════════════════════════

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isProcessing => _isProcessing;
  bool get isAvailable => _ragService.isAvailable;
  bool get hasMessages => _messages.isNotEmpty;
  ChatThread? get currentThread => _currentThread;

  // ═══════════════════════════════════════════════════════════════════════════
  //  Thread management
  // ═══════════════════════════════════════════════════════════════════════════

  /// Load an existing thread and restore its messages into the UI.
  Future<void> loadThread(ChatThread thread) async {
    if (thread.userId != _currentUserId) {
      _logger.w('Chat action: blocked loading thread ${thread.id} owned by another account');
      return;
    }
    _logger.d('Chat action: load thread ${thread.id}');
    _currentThread = thread;
    _messages.clear();

    final entities = _chatService.getMessagesForThread(thread.id);
    for (final entity in entities) {
      _messages.add(_entityToUiMessage(entity));
    }

    _logger.d('Chat action: loaded ${_messages.length} messages for thread ${thread.id}');
    notifyListeners();
  }

  /// Start a fresh conversation. The thread is lazily created on first message.
  void startNewChat() {
    _logger.d('Chat action: start new chat (currentThread=${_currentThread?.id})');
    _currentThread = null;
    _messages.clear();
    notifyListeners();
  }

  /// Ensure a thread exists for the current conversation.
  /// Creates one on-demand if needed (lazy thread creation).
  Future<ChatThread> _ensureThread() async {
    if (_currentThread != null) return _currentThread!;

    _currentThread = await _chatService.startGlobalThread(title: null, userId: _currentUserId);
    _logger.i('Created new chat thread: ${_currentThread!.id}');
    return _currentThread!;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  Send message (with auto-save)
  // ═══════════════════════════════════════════════════════════════════════════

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
    bool isError = false;

    try {
      await for (final chunk in _ragService.queryStream(
        trimmed,
        priorTurns: priorTurns,
        depth: ServiceLocator().activeRetrievalDepth,
      )) {
        buffer.write(chunk);
        _updateMessage(aiMessageId, content: buffer.toString());
      }

      final debugNotes = await _ragService.getSourceDebugNotes(trimmed, priorTurns: priorTurns);
      _logSourceDebug(debugNotes);
      final sourceNotes = _chatSourceService.buildSourceNotes(debugNotes, _currentThread?.noteId);
      sources = sourceNotes;
      _updateMessage(aiMessageId, content: buffer.toString(), sourceNotes: sourceNotes, isLoading: false);

      _logger.i('Chat response complete: ${buffer.length} chars, ${sourceNotes.length} sources');
    } on RagQueryException catch (e) {
      isError = _shouldMarkRagMessageAsError(e.message);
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

  // ═══════════════════════════════════════════════════════════════════════════
  //  Clear / delete
  // ═══════════════════════════════════════════════════════════════════════════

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

  // ═══════════════════════════════════════════════════════════════════════════
  //  Helpers
  // ═══════════════════════════════════════════════════════════════════════════

  /// Convert a persisted [ChatMessageEntity] to a UI [ChatMessage].
  ChatMessage _entityToUiMessage(ChatMessageEntity entity) => ChatMessage(
    id: entity.id.toString(),
    content: entity.content,
    isUser: entity.role == 'user',
    timestamp: entity.createdAt,
    sourceNotes: _chatSourceService.resolveSourceNotes(entity, _currentThread?.noteId),
  );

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

  void _logSourceDebug(List<Note> notes) {
    if (notes.isEmpty) {
      _logger.d('Source debug: no notes resolved');
      return;
    }

    final metadata = notes.map((n) => 'id=${n.id}(len=${n.contentJson.length})').join(', ');
    _logger.d('Source debug: resolved ${notes.length} note(s) [$metadata]');
  }

  bool _shouldMarkRagMessageAsError(String message) {
    final normalized = message.toLowerCase();
    if (normalized.contains('authentication failed')) return true;
    if (normalized.contains('quota exceeded')) return true;
    if (normalized.contains('unable to process')) return true;
    if (normalized.contains('something went wrong')) return true;
    return false;
  }
}

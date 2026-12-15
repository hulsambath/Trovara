import 'package:logger/logger.dart';
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/services/ai/_providers/gemini_embedding_provider.dart';
import 'package:trovara/core/services/ai/_providers/onnx_embedding_provider.dart';
import 'package:trovara/core/services/ai/_providers/openai_compatible_embedding_provider.dart';
import 'package:trovara/core/services/ai/embedding_api_exception.dart';
import 'package:trovara/core/services/ai/embedding_chunker.dart';
import 'package:trovara/core/services/ai/on_device_model_manifest.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/core/services/notes/text_parser_service.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/models/note_embedding.dart';

export 'package:trovara/core/services/ai/embedding_api_exception.dart';

enum EmbeddingProvider { openAiCompatible, gemini, onnx }

/// Converts note content into vector embeddings via cloud APIs or on-device ONNX.
///
/// Responsibilities:
/// - Extract plain text from Quill Delta JSON via [TextParserService]
/// - Chunk long notes into ~500-token segments with overlap
/// - Delegate vector generation to [OpenAiCompatibleEmbeddingProvider],
///   [GeminiEmbeddingProvider], or [OnnxEmbeddingProvider]
/// - Persist embeddings via [IEmbeddingRepository] and track stale/pending notes
class EmbeddingService {
  static const String defaultBaseUrl = 'https://openrouter.ai/api/v1';
  static const String defaultEmbeddingModel = 'openai/text-embedding-3-large';
  static const String defaultGeminiEmbeddingModel = 'gemini-embedding-001';
  static const String defaultOnnxEmbeddingModel = OnDeviceModelManifest.version;

  final IEmbeddingRepository _embeddingRepository;
  final EmbeddingProvider _provider;
  final String _apiKey;
  final String _modelName;
  final String _baseUrl;
  final String? _siteUrl;
  final String? _appName;
  final OnDeviceModelService? _onDeviceModelService;
  final Logger _logger = Logger();

  OpenAiCompatibleEmbeddingProvider? _openAiProvider;
  GeminiEmbeddingProvider? _geminiProvider;
  OnnxEmbeddingProvider? _onnxProvider;
  bool _isInitialized = false;
  EmbeddingApiException? _lastError;
  final List<Note> _pendingQueue = [];

  EmbeddingService({
    required IEmbeddingRepository embeddingRepository,
    EmbeddingProvider provider = EmbeddingProvider.openAiCompatible,
    required String apiKey,
    String modelName = defaultEmbeddingModel,
    String baseUrl = defaultBaseUrl,
    String? siteUrl,
    String? appName,
    OnDeviceModelService? onDeviceModelService,
    OnnxEmbeddingProvider? onnxProvider,
  }) : _embeddingRepository = embeddingRepository,
       _provider = provider,
       _apiKey = apiKey,
       _modelName = modelName,
       _baseUrl = baseUrl,
       _siteUrl = siteUrl,
       _appName = appName,
       _onDeviceModelService = onDeviceModelService,
       _onnxProvider = onnxProvider;

  EmbeddingApiException? get lastError => _lastError;
  int get pendingCount => _pendingQueue.length;
  EmbeddingProvider get provider => _provider;

  /// Whether the service has a ready backend (ONNX model on disk or valid cloud key).
  bool get isAvailable {
    if (!_isInitialized) return false;
    if (_provider == EmbeddingProvider.onnx) return _onnxProvider != null;
    return _apiKey.isNotEmpty;
  }

  /// Initialize the embedding backend and underlying [IEmbeddingRepository].
  Future<void> initialize() async {
    if (_isInitialized) return;
    await _embeddingRepository.initialize();

    switch (_provider) {
      case EmbeddingProvider.onnx:
        if (_onnxProvider == null && _onDeviceModelService != null) {
          final loaded = await _onDeviceModelService.tryLoadLocal();
          if (loaded && _onDeviceModelService.cachedPaths != null) {
            _onnxProvider = _buildOnnxProvider(_onDeviceModelService.cachedPaths!);
          }
        }
        _isInitialized = true;
        _logger.i('EmbeddingService initialized (ONNX, ready=${_onnxProvider != null}, model=$_modelName)');
        return;
      case EmbeddingProvider.openAiCompatible:
        if (_apiKey.isEmpty) {
          _logger.w('EmbeddingService: No API key provided — embedding disabled');
          return;
        }
        _openAiProvider = OpenAiCompatibleEmbeddingProvider(
          apiKey: _apiKey,
          baseUrl: _baseUrl,
          modelName: _modelName,
          siteUrl: _siteUrl,
          appName: _appName,
        );
        _isInitialized = true;
        _logger.i('EmbeddingService initialized (OpenAI-compatible, model=$_modelName)');
        return;
      case EmbeddingProvider.gemini:
        if (_apiKey.isEmpty) {
          _logger.w('EmbeddingService: No API key provided — embedding disabled');
          return;
        }
        _geminiProvider = GeminiEmbeddingProvider(apiKey: _apiKey, modelName: _modelName);
        _isInitialized = true;
        _logger.i('EmbeddingService initialized (Gemini, model=$_modelName)');
        return;
    }
  }

  /// Activates the on-device ONNX provider after [OnDeviceModelService.ensureReady].
  Future<void> activateOnnx(ResolvedModelPaths paths) async {
    await _embeddingRepository.initialize();
    await _onnxProvider?.dispose();
    _onnxProvider = _buildOnnxProvider(paths);
    _isInitialized = true;
  }

  /// Deactivates and disposes the on-device ONNX provider (e.g. after model deletion).
  Future<void> deactivateOnnx() async {
    await _onnxProvider?.dispose();
    _onnxProvider = null;
  }

  OnnxEmbeddingProvider _buildOnnxProvider(ResolvedModelPaths paths) => OnnxEmbeddingProvider(
    encoderPath: paths.encoder,
    tokenizerPath: paths.tokenizer,
    embeddingDim: OnDeviceModelManifest.embeddingDim,
    maxSequenceTokens: OnDeviceModelManifest.maxSequenceTokens,
  );

  /// Generate and store embeddings for a single note.
  Future<void> embedNote(Note note) async {
    if (!isAvailable) {
      if (_provider == EmbeddingProvider.onnx || _apiKey.isNotEmpty) _addToPendingQueue(note);
      return;
    }

    try {
      final embeddingInputs = buildEmbeddingInputs(note);
      if (embeddingInputs.isEmpty) {
        _logger.d('Skipping empty note ${note.id}');
        return;
      }

      final signature = EmbeddingChunker.computeContentSignature(embeddingInputs, modelName: _modelName);
      await _embeddingRepository.deleteByNoteId(note.id);

      final title = note.title.trim();
      final content = TextParserService.parseQuillContent(note.contentJson).trim();
      final chunks = EmbeddingChunker.chunkText(content.isEmpty ? title : content);

      for (int i = 0; i < chunks.length; i++) {
        final vector = await _generateEmbedding(embeddingInputs[i], isQuery: false);
        if (vector == null) {
          _logger.w('Failed to generate embedding for note ${note.id} chunk $i');
          _addToPendingQueue(note);
          return;
        }

        await _embeddingRepository.saveEmbedding(
          NoteEmbedding(
            noteId: note.id,
            chunkIndex: i,
            chunkText: chunks[i],
            embeddingData: NoteEmbedding.serializeEmbedding(vector),
            modelVersion: _modelName,
            contentSignature: signature,
            noteUpdatedAt: note.updatedAt,
          ),
        );
      }

      _logger.i('Embedded note ${note.id}: ${chunks.length} chunk(s)');
    } catch (e) {
      _logger.e('Failed to embed note ${note.id}: $e');
      _addToPendingQueue(note);
    }
  }

  /// Embed a user query for similarity comparison.
  Future<List<double>?> embedQuery(String query) async {
    if (!isAvailable) return null;
    return _generateEmbedding(query, isQuery: true);
  }

  Future<void> deleteEmbeddingsForNote(int noteId) async {
    await _embeddingRepository.deleteByNoteId(noteId);
    _logger.d('Deleted embeddings for note $noteId');
  }

  /// Check if a note's embeddings are stale (missing, model mismatch, or changed content).
  Future<bool> isNoteStale(Note note) async {
    final embeddings = _embeddingRepository.getEmbeddingsByNoteId(note.id);
    if (embeddings.isEmpty) return true;

    final stored = embeddings.first;
    if (stored.modelVersion != _modelName) return true;
    if (stored.contentSignature.isEmpty) return stored.noteUpdatedAt.isBefore(note.updatedAt);

    final inputs = buildEmbeddingInputs(note);
    if (inputs.isEmpty) return true;
    return stored.contentSignature != EmbeddingChunker.computeContentSignature(inputs, modelName: _modelName);
  }

  Future<void> reembedStaleNotes(List<Note> notes) async {
    if (!isAvailable) return;
    int staleCount = 0;
    for (final note in notes) {
      if (note.isDeleted) continue;
      if (await isNoteStale(note)) {
        await embedNote(note);
        staleCount++;
      }
    }
    _logger.i('Re-embedded $staleCount stale note(s) out of ${notes.length}');
  }

  Future<void> processPendingEmbeddings() async {
    if (!isAvailable || _pendingQueue.isEmpty) return;
    _logger.i('Processing ${_pendingQueue.length} pending embedding(s)');
    final queue = List<Note>.from(_pendingQueue);
    _pendingQueue.clear();
    for (final note in queue) {
      await embedNote(note);
    }
  }

  Future<void> reembedAll(List<Note> notes) async {
    if (!isAvailable) return;
    _logger.i('Re-embedding all ${notes.length} note(s) (model upgrade)');
    await _embeddingRepository.deleteAll();
    for (final note in notes) {
      if (note.isDeleted) continue;
      await embedNote(note);
    }
  }

  /// Build the exact embedding-input strings for a note (used by [embedNote] & [isNoteStale]).
  List<String> buildEmbeddingInputs(Note note) {
    final title = note.title.trim();
    final content = TextParserService.parseQuillContent(note.contentJson).trim();
    final textForChunking = content.isEmpty ? title : content;
    if (textForChunking.isEmpty) return [];
    final chunks = EmbeddingChunker.chunkText(textForChunking);
    return chunks
        .map((chunk) => content.isEmpty ? chunk : EmbeddingChunker.buildEmbeddingInput(title: title, chunkText: chunk))
        .toList();
  }

  Future<List<double>?> _generateEmbedding(String text, {required bool isQuery}) async {
    try {
      switch (_provider) {
        case EmbeddingProvider.onnx:
          _lastError = null;
          return await _onnxProvider?.embed(text, isQuery: isQuery);
        case EmbeddingProvider.gemini:
          if (_geminiProvider == null) return null;
          _lastError = null;
          return await _geminiProvider!.embed(text);
        case EmbeddingProvider.openAiCompatible:
          if (_openAiProvider == null) return null;
          final (vec, res) = await _openAiProvider!.embed(text);
          if (vec == null && res != null) {
            _lastError = EmbeddingApiException.fromHttp(statusCode: res.statusCode, body: res.body);
            _logger.e('Embedding API error (${res.statusCode}): ${_lastError!.message}');
            return null;
          }
          _lastError = null;
          return vec;
      }
    } catch (e) {
      _lastError = EmbeddingApiException(statusCode: null, message: e.toString());
      _logger.e('Embedding API error: $e');
      return null;
    }
  }

  void _addToPendingQueue(Note note) {
    if (!_pendingQueue.any((n) => n.id == note.id)) {
      _pendingQueue.add(note);
      _logger.d('Added note ${note.id} to pending embedding queue (queue size: ${_pendingQueue.length})');
    }
  }
}

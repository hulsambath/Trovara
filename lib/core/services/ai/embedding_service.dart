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
class EmbeddingService {
  static const String defaultBaseUrl = 'https://openrouter.ai/api/v1';
  static const String defaultEmbeddingModel = 'openai/text-embedding-3-large';
  static const String defaultGeminiEmbeddingModel = 'gemini-embedding-001';
  static const String defaultOnnxEmbeddingModel = OnDeviceModelManifest.version;

  final IEmbeddingRepository _embeddingRepository;
  final EmbeddingProvider _cloudProvider;
  final String _apiKey;
  final String _cloudModelName;
  final String _baseUrl;
  final String? _siteUrl;
  final String? _appName;
  final OnDeviceModelService? _onDeviceModelService;
  final Logger _logger = Logger();

  bool _preferOnDevice = false;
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
       _cloudProvider = provider,
       _apiKey = apiKey,
       _cloudModelName = modelName,
       _baseUrl = baseUrl,
       _siteUrl = siteUrl,
       _appName = appName,
       _onDeviceModelService = onDeviceModelService,
       _onnxProvider = onnxProvider;

  EmbeddingApiException? get lastError => _lastError;
  int get pendingCount => _pendingQueue.length;
  EmbeddingProvider get provider => _preferOnDevice ? EmbeddingProvider.onnx : _cloudProvider;
  String get _effectiveModelName => provider == EmbeddingProvider.onnx ? defaultOnnxEmbeddingModel : _cloudModelName;

  /// Whether the service has a ready backend (ONNX model on disk or valid cloud key).
  bool get isAvailable {
    if (!_isInitialized) return false;
    if (provider == EmbeddingProvider.onnx) return _onnxProvider != null;
    return _apiKey.isNotEmpty;
  }

  /// Switches between on-device ONNX embeddings and the configured cloud provider.
  Future<void> setPreferOnDevice(bool preferOnDevice) async {
    _preferOnDevice = preferOnDevice;
    if (preferOnDevice) {
      await _tryInitOnnxFromDisk();
    } else if (_isInitialized) {
      _ensureCloudProviderInitialized();
    }
  }

  Future<void> _tryInitOnnxFromDisk() async {
    if (_onnxProvider != null || _onDeviceModelService == null) return;
    final loaded = await _onDeviceModelService.tryLoadLocal();
    if (loaded && _onDeviceModelService.cachedPaths != null) {
      _onnxProvider = _buildOnnxProvider(_onDeviceModelService.cachedPaths!);
    }
  }

  void _ensureCloudProviderInitialized() {
    if (_apiKey.isEmpty) return;
    if (_cloudProvider == EmbeddingProvider.openAiCompatible) {
      _openAiProvider ??= OpenAiCompatibleEmbeddingProvider(
        apiKey: _apiKey,
        baseUrl: _baseUrl,
        modelName: _cloudModelName,
        siteUrl: _siteUrl,
        appName: _appName,
      );
    } else if (_cloudProvider == EmbeddingProvider.gemini) {
      _geminiProvider ??= GeminiEmbeddingProvider(apiKey: _apiKey, modelName: _cloudModelName);
    }
  }

  /// Initialize the embedding backend and underlying [IEmbeddingRepository].
  Future<void> initialize() async {
    if (_isInitialized) return;
    await _embeddingRepository.initialize();

    if (provider == EmbeddingProvider.onnx) {
      await _tryInitOnnxFromDisk();
      _isInitialized = true;
      _logger.i('EmbeddingService initialized (ONNX, ready=${_onnxProvider != null}, model=$_effectiveModelName)');
      return;
    }

    if (_apiKey.isEmpty) {
      _logger.w('EmbeddingService: No API key provided — embedding disabled');
      return;
    }
    _ensureCloudProviderInitialized();
    _isInitialized = true;
    _logger.i('EmbeddingService initialized ($provider, model=$_effectiveModelName)');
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
      if (provider == EmbeddingProvider.onnx || _apiKey.isNotEmpty) _addToPendingQueue(note);
      return;
    }

    try {
      final embeddingInputs = buildEmbeddingInputs(note);
      if (embeddingInputs.isEmpty) {
        _logger.d('Skipping empty note ${note.id}');
        return;
      }

      final modelName = _effectiveModelName;
      final signature = EmbeddingChunker.computeContentSignature(embeddingInputs, modelName: modelName);
      await _embeddingRepository.deleteByNoteId(note.id);
      final chunks = _chunkTexts(note);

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
            modelVersion: modelName,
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
  Future<List<double>?> embedQuery(String query) async => isAvailable ? _generateEmbedding(query, isQuery: true) : null;

  Future<void> deleteEmbeddingsForNote(int noteId) => _embeddingRepository.deleteByNoteId(noteId);

  /// Check if a note's embeddings are stale (missing, model mismatch, or changed content).
  Future<bool> isNoteStale(Note note) async {
    final embeddings = _embeddingRepository.getEmbeddingsByNoteId(note.id);
    if (embeddings.isEmpty) return true;

    final stored = embeddings.first;
    final modelName = _effectiveModelName;
    if (stored.modelVersion != modelName) return true;
    if (stored.contentSignature.isEmpty) return stored.noteUpdatedAt.isBefore(note.updatedAt);

    final inputs = buildEmbeddingInputs(note);
    if (inputs.isEmpty) return true;
    return stored.contentSignature != EmbeddingChunker.computeContentSignature(inputs, modelName: modelName);
  }

  Future<void> reembedStaleNotes(List<Note> notes) async {
    if (!isAvailable) return;
    int staleCount = 0;
    for (final note in notes) {
      if (!note.isDeleted && await isNoteStale(note)) {
        await embedNote(note);
        staleCount++;
      }
    }
    _logger.i('Re-embedded $staleCount stale note(s) out of ${notes.length}');
  }

  Future<void> processPendingEmbeddings() async {
    if (!isAvailable || _pendingQueue.isEmpty) return;
    _logger.i('Processing ${_pendingQueue.length} pending embedding(s)');
    final queue = List<Note>.from(_pendingQueue)..clear();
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

  List<String> _chunkTexts(Note note) {
    final title = note.title.trim();
    final content = TextParserService.parseQuillContent(note.contentJson).trim();
    final text = content.isEmpty ? title : content;
    return text.isEmpty ? const [] : EmbeddingChunker.chunkText(text);
  }

  /// Build the exact embedding-input strings for a note (used by [embedNote] & [isNoteStale]).
  List<String> buildEmbeddingInputs(Note note) {
    final title = note.title.trim();
    final content = TextParserService.parseQuillContent(note.contentJson).trim();
    final chunks = _chunkTexts(note);
    if (chunks.isEmpty) return [];
    return chunks
        .map((chunk) => content.isEmpty ? chunk : EmbeddingChunker.buildEmbeddingInput(title: title, chunkText: chunk))
        .toList();
  }

  Future<List<double>?> _generateEmbedding(String text, {required bool isQuery}) async {
    try {
      switch (provider) {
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

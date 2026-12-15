import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:trovara/core/base/base_view_model.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/ai/byok_key_store.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/ai/chat_tier_resolver.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/core/services/ai/vector_search_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';

class AiSettingsViewModel extends BaseViewModel {
  AiSettingsViewModel({
    ChatTierResolver? tierResolver,
    ByokKeyStore? byokKeyStore,
    ProAccessService? proAccessService,
    OnDeviceModelService? onDeviceModelService,
    EmbeddingService? embeddingService,
    NoteService? noteService,
    VectorSearchService? vectorSearchService,
    String? Function()? currentUserIdProvider,
  }) : _tierResolver = tierResolver ?? ServiceLocator().chatTierResolver,
       _byokKeyStore = byokKeyStore ?? ServiceLocator().byokKeyStore,
       _proAccessService = proAccessService ?? ServiceLocator().proAccessService,
       _onDeviceModelService = onDeviceModelService ?? ServiceLocator().onDeviceModelService,
       _embeddingService = embeddingService ?? ServiceLocator().embeddingService,
       _noteService = noteService ?? ServiceLocator().noteService,
       _vectorSearchService = vectorSearchService ?? ServiceLocator().vectorSearchService,
       _currentUserIdProvider = currentUserIdProvider ?? (() => ServiceLocator().googleDriveService.currentUser?.id) {
    _tierResolver.addListener(_onDependencyChanged);
    _proAccessService.addListener(_onDependencyChanged);
  }

  final ChatTierResolver _tierResolver;
  final ByokKeyStore _byokKeyStore;
  final ProAccessService _proAccessService;
  final OnDeviceModelService _onDeviceModelService;
  final EmbeddingService _embeddingService;
  final NoteService _noteService;
  final VectorSearchService _vectorSearchService;
  final String? Function() _currentUserIdProvider;

  bool _isDisposed = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  bool _isReindexing = false;
  bool _isValidatingKey = false;
  String? _byokValidationError;
  String? _byokStatusMessage;
  String? _modelStatusMessage;
  String? _modelErrorMessage;

  ChatEngine get activeEngine => _tierResolver.resolveEngine();
  bool get isProUnlocked => _proAccessService.isProUnlocked;
  bool get hasByokKey => _byokKeyStore.hasKey;
  bool get isModelReady => _onDeviceModelService.isReady;
  bool get isEmbeddingAvailable => _embeddingService.isAvailable;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  bool get isReindexing => _isReindexing;
  bool get isValidatingKey => _isValidatingKey;
  String get modelSizeLabel => OnDeviceModelService.approxSizeLabel;
  String? get byokValidationError => _byokValidationError;
  String? get byokStatusMessage => _byokStatusMessage;
  String? get modelStatusMessage => _modelStatusMessage;
  String? get modelErrorMessage => _modelErrorMessage;

  int get indexedNotesCount => _vectorSearchService.getStats().uniqueNotes;
  int get totalNotesCount => _noteService.notes.where((n) => !n.isDeleted).length;

  /// Returns a masked representation of the saved BYOK key (e.g. `AIza••••1234`).
  String? get maskedByokKey {
    final key = _byokKeyStore.key;
    if (key == null || key.isEmpty) return null;
    if (key.length <= 8) return '••••••••';
    return '${key.substring(0, 4)}••••${key.substring(key.length - 4)}';
  }

  /// Selects [engine] if allowed. Returns `false` when Pro Cloud is chosen
  /// without an active Pro entitlement so the view can open `/pro/paywall`.
  Future<bool> selectEngine(ChatEngine engine) async {
    if (engine == ChatEngine.premiumCloud && !isProUnlocked) {
      return false;
    }
    if (engine == ChatEngine.byokCloud && !hasByokKey) {
      _byokValidationError = tr('settings.ai.byok_required_for_engine');
      _safeNotify();
      return true;
    }
    _byokValidationError = null;
    await _tierResolver.setPreferredEngine(engine);
    await _embeddingService.setPreferOnDevice(engine == ChatEngine.onDevice);
    _safeNotify();
    return true;
  }

  /// Validates the raw key format without persisting it.
  String? validateByokKeyFormat(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return tr('settings.ai.byok_error_empty');
    if (trimmed.contains(RegExp(r'\s'))) return tr('settings.ai.byok_error_whitespace');
    if (trimmed.length < 10) return tr('settings.ai.byok_error_too_short');
    return null;
  }

  Future<bool> saveByokKey(String rawKey) async {
    _isValidatingKey = true;
    _byokValidationError = null;
    _byokStatusMessage = null;
    _safeNotify();

    final error = validateByokKeyFormat(rawKey);
    if (error != null) {
      _byokValidationError = error;
      _isValidatingKey = false;
      _safeNotify();
      return false;
    }

    await _byokKeyStore.setKey(rawKey.trim());
    if (!isProUnlocked && _tierResolver.preferredEngine == null) {
      await _tierResolver.setPreferredEngine(ChatEngine.byokCloud);
    }
    _isValidatingKey = false;
    _byokStatusMessage = tr('settings.ai.byok_saved');
    _safeNotify();
    return true;
  }

  Future<void> clearByokKey() async {
    await _byokKeyStore.clear();
    if (_tierResolver.preferredEngine == ChatEngine.byokCloud) {
      await _tierResolver.setPreferredEngine(null);
    }
    _byokValidationError = null;
    _byokStatusMessage = tr('settings.ai.byok_cleared');
    _safeNotify();
  }

  Future<void> downloadModel() async {
    if (_isDownloading) return;
    _isDownloading = true;
    _downloadProgress = 0.0;
    _modelErrorMessage = null;
    _modelStatusMessage = null;
    _safeNotify();

    StreamSubscription<DownloadProgress>? sub;
    try {
      sub = _onDeviceModelService.progressStream.listen((p) {
        _downloadProgress = p.fraction;
        _safeNotify();
      });
      final paths = await _onDeviceModelService.ensureReady();
      await _embeddingService.activateOnnx(paths);
      await _embeddingService.processPendingEmbeddings();
      await _embeddingService.reembedStaleNotes(_noteService.notesForUser(_currentUserIdProvider()));
      _modelStatusMessage = tr('settings.ai.model_ready');
    } catch (e) {
      _modelErrorMessage = tr('settings.ai.model_download_failed', namedArgs: {'error': '$e'});
    } finally {
      await sub?.cancel();
      _isDownloading = false;
      _safeNotify();
    }
  }

  Future<void> deleteModel() async {
    _modelErrorMessage = null;
    _modelStatusMessage = null;
    await _embeddingService.deactivateOnnx();
    await _onDeviceModelService.deleteModel();
    _modelStatusMessage = tr('settings.ai.model_deleted');
    _safeNotify();
  }

  Future<void> reindexAllNotes() async {
    if (_isReindexing) return;
    _isReindexing = true;
    _modelErrorMessage = null;
    _modelStatusMessage = null;
    _safeNotify();

    try {
      if (!_embeddingService.isAvailable) {
        _modelErrorMessage = tr('settings.ai.reindex_unavailable');
        return;
      }
      final notes = _noteService.notes;
      await _embeddingService.reembedAll(notes);
      _modelStatusMessage = tr('settings.ai.reindex_success', namedArgs: {'count': '$totalNotesCount'});
    } catch (e) {
      _modelErrorMessage = tr('settings.ai.reindex_failed', namedArgs: {'error': '$e'});
    } finally {
      _isReindexing = false;
      _safeNotify();
    }
  }

  void _onDependencyChanged() => _safeNotify();

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _tierResolver.removeListener(_onDependencyChanged);
    _proAccessService.removeListener(_onDependencyChanged);
    super.dispose();
  }
}

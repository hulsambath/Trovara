import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trovara/core/base/base_view_model.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/notes/text_parser_service.dart';
import 'package:trovara/core/services/sync/google_drive_sync_service.dart';
import 'package:trovara/models/note.dart';

class NotesViewModel extends BaseViewModel {
  static NotesViewModel? _instance;
  static NotesViewModel? get instance => _instance;

  final NoteService _noteService;
  final GoogleDriveSyncService? _syncService;
  final GoogleDriveService _driveService;
  final String? Function()? _currentUserIdProvider;
  final Logger _logger = Logger();

  List<Note> _notes = [];
  final Map<int, ({String preview, String full})> _previewCache = {};
  bool _isLoading = true;
  bool _isDisposed = false;
  late ScrollController _scrollController;

  List<Note> get notes => _notes;
  bool get isLoading => _isLoading;
  ScrollController get scrollController => _scrollController;

  /// Pre-computed 150-char preview text for [note].
  String previewFor(Note note) => _previewCache[note.id]?.preview ?? '';

  /// Pre-computed full plain text for [note] (used when expanding a card).
  String fullTextFor(Note note) => _previewCache[note.id]?.full ?? '';

  NotesViewModel({
    NoteService? noteService,
    GoogleDriveSyncService? syncService,
    GoogleDriveService? driveService,
    String? Function()? currentUserIdProvider,
  }) : _noteService = noteService ?? ServiceLocator().noteService,
       _syncService = syncService,
       _driveService = driveService ?? ServiceLocator().googleDriveService,
       _currentUserIdProvider = currentUserIdProvider {
    _instance = this;
    _scrollController = ScrollController();
    Future.microtask(() => _initialize());
  }

  Future<void> _initialize() async {
    try {
      _isLoading = true;
      notifyListeners();

      // Clean up any notes that have been in the trash longer than 30 days.
      await _noteService.purgeExpiredDeletedNotes();

      // Add listener for automatic refresh
      _noteService.addListener(_onDataChanged);

      _loadNotes();
    } catch (e) {
      _isLoading = false;
      notifyListeners();
    }
  }

  void scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    }
  }

  String? get _currentUserId =>
      _currentUserIdProvider != null ? _currentUserIdProvider() : _driveService.currentUser?.id;

  void _loadNotes() {
    if (_isDisposed) return;

    // Scope by current user (or anonymous-only when signed out).
    _notes = _noteService.notesForUser(_currentUserId);
    _notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    _previewCache.clear();
    for (final note in _notes) {
      if (note.contentJson.isEmpty) {
        _previewCache[note.id] = (preview: '', full: '');
        continue;
      }
      final full = TextParserService.parseQuillContent(note.contentJson);
      final preview = full.length > 150 ? '${full.substring(0, 150)}...' : full;
      _previewCache[note.id] = (preview: preview, full: full);
    }

    _isLoading = false;
    notifyListeners();
  }

  void _onDataChanged() {
    // Only refresh if not disposed
    if (!_isDisposed) {
      _loadNotes();
    }
  }

  Future<void> refreshNotes() async {
    if (_isDisposed) return;

    _isLoading = true;
    notifyListeners();
    await Future.delayed(const Duration(milliseconds: 300));
    _loadNotes();
  }

  void createNewNote(BuildContext context) {
    context.push('/note').then((_) {
      // Refresh notes when returning from creating a new note
      _loadNotes();
    });
  }

  void openNote(BuildContext context, Note note) {
    context.push('/note?noteId=${note.id}').then((_) {
      // Refresh notes when returning from editing a note
      _loadNotes();
    });
  }

  void showNoteOptions(BuildContext context, Note note) {
    showModalBottomSheet(context: context, builder: (context) => _buildNoteOptionsSheet(context, note));
  }

  Widget _buildNoteOptionsSheet(BuildContext context, Note note) => Container(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: Icon(
            note.isFavorite ? Icons.favorite_rounded : LucideIcons.heart,
            color: note.isFavorite ? Colors.red : null,
          ),
          title: Text(note.isFavorite ? 'Remove from favorites' : 'Add to favorites'),
          onTap: () {
            Navigator.pop(context);
            toggleFavorite(note);
          },
        ),
        ListTile(
          leading: const Icon(LucideIcons.squarePen),
          title: const Text('Edit'),
          onTap: () {
            Navigator.pop(context);
            openNote(context, note);
          },
        ),
        ListTile(
          leading: const Icon(LucideIcons.trash, color: Colors.red),
          title: const Text('Delete', style: TextStyle(color: Colors.red)),
          onTap: () {
            Navigator.pop(context);
            _deleteNote(context, note);
          },
        ),
      ],
    ),
  );

  Future<void> toggleFavorite(Note note) async {
    note.toggleFavorite();
    await _noteService.updateNote(note);
    // No need to manually refresh - listener will handle it
  }

  Future<void> _deleteNote(BuildContext context, Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Note'),
        content: Text('Are you sure you want to delete "${note.title}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        if (note.driveFileId != null && _driveService.isSignedIn) {
          // If we have a Drive file ID and signed in, use Drive-integrated method
          await _noteService.softDeleteNoteWithDriveSync(note.id);
        } else {
          // Otherwise, just delete locally
          await _noteService.softDeleteNote(note.id);
        }
        // No need to manually refresh - listener will handle it
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Note moved to Recently Deleted. It will be permanently removed after 30 days.'),
            ),
          );
        }
      } catch (e) {
        _logger.e('Failed to delete note: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Failed to delete note: $e'), backgroundColor: Colors.red));
        }
      }
    }
  }

  /// Syncs data with Google Drive
  Future<void> syncWithGoogleDrive(BuildContext context) async {
    final syncService = _syncService ?? ServiceLocator().googleDriveSyncService;
    // Use the dedicated sync service with loading overlay and toast
    final result = await syncService.syncWithLoadingOverlay(context);

    // Show result toast
    syncService.showSyncResultToast(context, result);

    // Refresh notes after sync to show any changes
    if (result.isSuccess) {
      await refreshNotes();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _noteService.removeListener(_onDataChanged);
    _scrollController.dispose();
    if (_instance == this) {
      _instance = null;
    }
    super.dispose();
  }
}

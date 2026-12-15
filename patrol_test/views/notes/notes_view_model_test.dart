import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/models/folder.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/views/notes/notes_view_model.dart';
import 'package:trovara/views/notes/widgets/note_card.dart';

import '../../core/test_support.dart';

class _StubNoteRepository implements INoteRepository {
  final List<Note> _notes = [];
  final List<Function()> _listeners = [];

  void seed(List<Note> notes) {
    _notes
      ..clear()
      ..addAll(notes);
  }

  void notify() {
    for (final l in List<Function()>.from(_listeners)) {
      l();
    }
  }

  @override
  Future<void> initialize() async {}
  @override
  List<Note> getAllNotes() => List.unmodifiable(_notes);
  @override
  List<Note> getActiveNotes() => _notes.where((n) => !n.isDeleted && !n.isArchived).toList();
  @override
  List<Note> getActiveNotesForUser(String? userId) =>
      _notes.where((n) => !n.isDeleted && !n.isArchived && n.userId == userId).toList();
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
  Future<Note> createNote({
    String? title,
    String? contentJson,
    String? folderId,
    List<int>? customTagIds,
    String? userId,
  }) async => Note(title: title ?? '', contentJson: contentJson ?? '');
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
  }) async => Note(title: title ?? '', contentJson: contentJson ?? '');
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
  void addListener(Function() listener) => _listeners.add(listener);
  @override
  void removeListener(Function() listener) => _listeners.remove(listener);
  @override
  void dispose() {}
}

class _StubFolderRepository implements IFolderRepository {
  @override
  Future<void> initialize() async {}
  @override
  List<Folder> getAllFolders() => [];
  @override
  Folder? getFolderById(String folderId) => null;
  @override
  Future<Folder> createFolder({required String name, String? description, String? color}) async =>
      Folder(folderId: '', name: '');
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
  }) async => Folder(folderId: '', name: '');
  @override
  Future<void> updateFolder(Folder folder) async {}
  @override
  Future<void> deleteFolder(String folderId) async {}
  @override
  Folder? getDefaultFolder() => null;
  @override
  void addListener(Function() listener) {}
  @override
  void removeListener(Function() listener) {}
  @override
  void dispose() {}
}

class _StubGoogleDriveService extends GoogleDriveService {}

void main() {
  group('NotesViewModel pre-computed previews', () {
    late _StubNoteRepository noteRepo;
    late NoteService noteService;
    late _StubGoogleDriveService driveService;

    setUp(() {
      noteRepo = _StubNoteRepository();
      noteService = NoteService(noteRepository: noteRepo, folderRepository: _StubFolderRepository());
      driveService = _StubGoogleDriveService();
    });

    patrolTest('pre-computes previewFor (150 chars) and fullTextFor from Quill JSON on load', ($) async {
      final longBody = 'A' * 180;
      final note = Note(
        id: 1,
        title: 'Long Note',
        contentJson: '[{"insert":"$longBody\\n"}]',
        userId: 'user-1',
      );
      noteRepo.seed([note]);

      final vm = NotesViewModel(
        noteService: noteService,
        driveService: driveService,
        currentUserIdProvider: () => 'user-1',
      );
      await $.pump();

      expect(vm.notes, hasLength(1));
      expect(vm.fullTextFor(note), longBody);
      expect(vm.previewFor(note), '${'A' * 150}...');
      vm.dispose();
    });

    patrolTest('returns empty strings for empty note content and refreshes on change', ($) async {
      final note = Note(id: 2, title: 'Empty', contentJson: '', userId: 'user-1');
      noteRepo.seed([note]);

      final vm = NotesViewModel(
        noteService: noteService,
        driveService: driveService,
        currentUserIdProvider: () => 'user-1',
      );
      await $.pump();

      expect(vm.previewFor(note), isEmpty);
      expect(vm.fullTextFor(note), isEmpty);

      final updated = Note(
        id: 2,
        title: 'Updated',
        contentJson: '[{"insert":"Hello Trovara\\n"}]',
        userId: 'user-1',
      );
      noteRepo.seed([updated]);
      noteRepo.notify();
      await $.pump();

      expect(vm.previewFor(updated), 'Hello Trovara');
      expect(vm.fullTextFor(updated), 'Hello Trovara');
      vm.dispose();
    });
  });

  group('NoteCard pre-computed rendering', () {
    patrolTest('renders pre-computed previewText and fullPlainText without parsing contentJson', ($) async {
      final note = Note(
        id: 10,
        title: 'Card Title',
        contentJson: '[{"insert":"RAW_UNPARSED_CONTENT_SHOULD_NOT_APPEAR\\n"}]',
      );

      await $.pumpWidgetAndSettle(
        MaterialApp(
          home: Scaffold(
            body: NoteCard(
              note: note,
              previewText: 'Precomputed short preview',
              fullPlainText: 'Precomputed full plain text',
              onTap: () {},
              onLongPress: () {},
              onToggleFavorite: () {},
            ),
          ),
        ),
      );

      expect(find.text('Card Title'), findsOneWidget);
      expect(find.text('Precomputed short preview'), findsOneWidget);
      expect(find.textContaining('RAW_UNPARSED_CONTENT_SHOULD_NOT_APPEAR'), findsNothing);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/import/adapters/notion_adapter.dart';
import 'package:trovara/core/import/adapters/obsidian_adapter.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/models/folder.dart';
import 'package:trovara/models/note.dart';

import '../test_support.dart';

class _StubNoteRepository implements INoteRepository {
  final List<Note> _notes = [];
  int _nextId = 1;

  @override
  Future<void> initialize() async {}

  @override
  List<Note> getActiveNotes() => _notes.where((n) => !n.isDeleted).toList();

  @override
  List<Note> getActiveNotesForUser(String? userId) =>
      _notes.where((n) => !n.isDeleted && n.userId == userId).toList();

  @override
  List<Note> getAllNotes() => List.unmodifiable(_notes);

  @override
  Note? getNoteById(int id) => _notes.where((n) => n.id == id).firstOrNull;

  @override
  Note? getNoteBySync(String syncId) => _notes.where((n) => n.syncId == syncId).firstOrNull;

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
  List<Note> getDeletedNotes() => _notes.where((n) => n.isDeleted).toList();

  @override
  List<Note> getDeletedNotesForUser(String? userId) =>
      _notes.where((n) => n.isDeleted && n.userId == userId).toList();

  @override
  Future<Note> createNote({
    String? title,
    String? contentJson,
    String? folderId,
    List<int> customTagIds = const [],
    String? userId,
  }) async {
    final note = Note(
      id: _nextId++,
      title: title ?? 'Untitled',
      contentJson: contentJson ?? '{"ops":[{"insert":"\\n"}]}',
      folderId: folderId ?? 'default',
      customTagIds: customTagIds,
      userId: userId,
    );
    _notes.add(note);
    return note;
  }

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
  }) async {
    final note = Note(
      id: _nextId++,
      syncId: syncId,
      title: title ?? 'Untitled',
      contentJson: contentJson ?? '{"ops":[{"insert":"\\n"}]}',
      folderId: folderId ?? 'default',
      customTagIds: customTagIds,
      createdAt: createdAt,
      updatedAt: updatedAt,
      isFavorite: isFavorite,
      isArchived: isArchived,
      isDeleted: isDeleted,
      deletedAt: deletedAt,
      userId: userId,
      moodTags: moodTags,
      activityTags: activityTags,
      timeTags: timeTags,
      personalGrowthTags: personalGrowthTags,
    );
    _notes.add(note);
    return note;
  }

  @override
  Future<void> updateNote(Note note, {bool preserveTimestamps = false}) async {
    final idx = _notes.indexWhere((n) => n.id == note.id);
    if (idx >= 0) _notes[idx] = note;
  }

  @override
  Future<void> deleteNote(int id) async => _notes.removeWhere((n) => n.id == id);

  @override
  int get totalNotes => _notes.length;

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

class _StubFolderRepository implements IFolderRepository {
  final List<Folder> _folders = [Folder(folderId: 'default', name: 'Default', isDefault: true)];

  @override
  Future<void> initialize() async {}

  @override
  List<Folder> getAllFolders() => List.unmodifiable(_folders);

  @override
  Folder? getFolderById(String folderId) => _folders.where((f) => f.folderId == folderId).firstOrNull;

  @override
  Future<Folder> createFolder({required String name, String? description, String? color}) async {
    final folder = Folder(folderId: name, name: name, description: description, color: color);
    _folders.add(folder);
    return folder;
  }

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
  }) async {
    final folder = Folder(
      folderId: folderId,
      name: name,
      description: description,
      color: color,
      createdAt: createdAt,
      updatedAt: updatedAt,
      isDefault: isDefault,
      noteCount: noteCount,
    );
    _folders.add(folder);
    return folder;
  }

  @override
  Future<void> updateFolder(Folder folder) async {}

  @override
  Future<void> deleteFolder(String folderId) async {}

  @override
  Folder? getDefaultFolder() => _folders.first;

  @override
  void addListener(Function() listener) {}

  @override
  void removeListener(Function() listener) {}

  @override
  void dispose() {}
}

void main() {
  group('NoteService import userId isolation', () {
    late _StubNoteRepository noteRepo;
    late _StubFolderRepository folderRepo;
    late NoteService service;

    setUp(() async {
      // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
      SharedPreferences.setMockInitialValues({});
      noteRepo = _StubNoteRepository();
      folderRepo = _StubFolderRepository();
      service = NoteService(
        noteRepository: noteRepo,
        folderRepository: folderRepo,
        currentUserIdProvider: () => 'user-a',
      );
      await service.initialize();
    });

    patrolTest('Obsidian import stamps active signed-in userId', ($) async {
      final result = await service.importFromAdapter(ObsidianAdapter(), [
        {'path': 'Journal/Morning.md', 'content': '# Morning\n\nWoke up early.'},
      ]);

      expect(result.created, 1);
      expect(service.notesForUser('user-a').map((n) => n.title), equals(['Morning']));
      expect(service.notesForUser('user-a').single.userId, 'user-a');
      expect(service.notesForUser('user-b'), isEmpty);
      expect(service.notesForUser(null), isEmpty);
    });

    patrolTest('Notion import stamps active signed-in userId', ($) async {
      final result = await service.importFromAdapter(NotionAdapter(), [
        {'path': 'Notion Page abc123def45678901234567890123456.md', 'content': 'Notion body'},
      ]);

      expect(result.created, 1);
      expect(service.notesForUser('user-a'), hasLength(1));
      expect(service.notesForUser('user-a').single.userId, 'user-a');
      expect(service.notesForUser('user-b'), isEmpty);
      expect(service.notesForUser(null), isEmpty);
    });

    patrolTest('JSON import with null userId stamps active signed-in userId', ($) async {
      await service.importAllFromJson({
        'version': 1,
        'notes': [
          {
            'id': 0,
            'syncId': 'json-note-1',
            'title': 'Imported JSON Note',
            'contentJson': '{"ops":[{"insert":"hello\\n"}]}',
            'createdAt': '2026-01-01T00:00:00.000Z',
            'updatedAt': '2026-01-01T00:00:00.000Z',
            'userId': null,
            'folderId': 'default',
          },
        ],
        'folders': <Map<String, dynamic>>[],
      }, source: 'file-import');

      expect(service.notesForUser('user-a').map((n) => n.title), equals(['Imported JSON Note']));
      expect(service.notesForUser('user-a').single.userId, 'user-a');
      expect(service.notesForUser('user-b'), isEmpty);
      expect(service.notesForUser(null), isEmpty);
    });

    patrolTest('Storypad import stamps active signed-in userId', ($) async {
      await service.importAllFromJson({
        'version': 1,
        'tables': {
          'stories': [
            {
              'id': 1,
              'title': 'Storypad Entry',
              'content': 'Storypad body',
              'created_at': '2026-01-02T00:00:00.000Z',
              'updated_at': '2026-01-02T00:00:00.000Z',
            },
          ],
        },
      }, source: 'file-import');

      expect(service.notesForUser('user-a').map((n) => n.title), equals(['Storypad Entry']));
      expect(service.notesForUser('user-a').single.userId, 'user-a');
      expect(service.notesForUser('user-b'), isEmpty);
      expect(service.notesForUser(null), isEmpty);
    });
  });
}

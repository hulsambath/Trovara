import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/repository/interfaces/folder_repository.dart';
import 'package:trovara/core/repository/interfaces/note_repository.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/core/services/sync/google_drive_sync_service.dart';
import 'package:trovara/models/folder.dart';
import 'package:trovara/models/note.dart';

import '../test_support.dart';

class _Account extends Fake implements GoogleSignInAccount {
  @override
  final String id;
  _Account(this.id);
}

class _Drive extends Fake implements GoogleDriveService {
  @override
  _Account? currentUser = _Account('A');
  Map<String, dynamic>? remote;
  bool offline = false;
  int uploads = 0;
  void Function()? onDownload;

  @override
  Future<Map<String, dynamic>?> downloadJsonFromAppData(String fileName) async {
    onDownload?.call();
    return remote;
  }

  @override
  Future<void> uploadJsonToAppData({required String fileName, required Map<String, dynamic> json}) async {
    if (offline) throw StateError('offline');
    uploads++;
    remote = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
  }
}

class _Notes extends Fake implements INoteRepository {
  final List<Note> rows = [];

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
      id: 100 + rows.length,
      syncId: syncId,
      title: title!,
      contentJson: contentJson!,
      createdAt: createdAt,
      updatedAt: updatedAt,
      userId: userId,
      isDeleted: isDeleted,
      deletedAt: deletedAt,
    );
    rows.add(note);
    return note;
  }

  @override
  List<Note> getAllNotes() => rows;
  @override
  List<Note> getActiveNotes() => rows.where((n) => !n.isDeleted).toList();
  @override
  List<Note> getDeletedNotes() => rows.where((n) => n.isDeleted).toList();
  @override
  Note? getNoteBySync(String syncId) => rows.where((n) => n.syncId == syncId).firstOrNull;
  @override
  Note? getNoteById(int id) => rows.where((n) => n.id == id).firstOrNull;
  @override
  Future<void> updateNote(Note note, {bool preserveTimestamps = false}) async {}
  @override
  Future<void> deleteNote(int id) async => rows.removeWhere((n) => n.id == id);
}

class _Folders extends Fake implements IFolderRepository {
  @override
  List<Folder> getAllFolders() => [];
  @override
  Folder? getFolderById(String folderId) => null;
}

Note _note(int id, String owner) => Note(
  id: id,
  userId: owner,
  syncId: 'sync-$id',
  title: 'Example',
  contentJson: jsonEncode(deltaFromMarkdown('**Original**')),
  updatedAt: DateTime.utc(2025),
);

Map<String, dynamic> _backup(Note note) => {
  'notes': [note.toJson()],
  'folders': [],
};

void main() {
  late _Drive drive;
  late _Notes notes;
  late NoteService service;
  late GoogleDriveSyncService sync;

  setUp(() {
    // The analyzer only recognizes test/, while Patrol host tests live in patrol_test/.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    drive = _Drive();
    notes = _Notes()..rows.addAll([_note(1, 'A'), _note(2, 'B')]);
    service = NoteService(noteRepository: notes, folderRepository: _Folders(), driveService: drive);
    sync = GoogleDriveSyncService(driveService: drive, noteService: service);
  });

  patrolTest('first backup includes only the active account and a signed-out attempt cannot write', ($) async {
    await sync.syncNotes();
    expect((drive.remote!['notes'] as List).single['userId'], 'A');
    drive.currentUser = null;
    await expectLater(sync.syncNotes(), throwsStateError);
    expect(drive.uploads, 1);
  });

  patrolTest('offline rich edit survives failed upload, retry and replay with one stable identity', ($) async {
    drive.remote = _backup(notes.rows.first);
    final edited = jsonEncode(deltaFromMarkdown('**Offline** edit'));
    notes.rows.first
      ..updatedAt = DateTime.utc(2026)
      ..contentJson = edited;
    drive.offline = true;
    await expectLater(sync.syncNotes(), throwsStateError);
    expect(drive.uploads, 0);
    expect(notes.rows.first.contentJson, edited);
    drive.offline = false;
    for (var i = 0; i < 2; i++) {
      await sync.syncNotes();
      final row = (drive.remote!['notes'] as List).single;
      expect(row['syncId'], 'sync-1');
      expect(row['contentJson'], edited);
      expect(notes.rows.length, 2);
      expect(notes.rows.first.id, 1);
    }
  });

  patrolTest('switch during download aborts before import and upload, then A can retry', ($) async {
    drive.remote = _backup(_note(1, 'A')..title = 'Remote');
    drive.onDownload = () => drive.currentUser = _Account('B');
    await expectLater(sync.syncNotes(), throwsStateError);
    expect(notes.rows.first.title, 'Example');
    expect(drive.uploads, 0);
    drive.onDownload = null;
    drive.currentUser = _Account('A');
    await sync.syncNotes();
    expect((drive.remote!['notes'] as List).single['userId'], 'A');
  });

  patrolTest('reject a mixed-owner remote or a sync ID matching a different local owner', ($) async {
    for (final row in [_note(3, 'B'), _note(2, 'A')]) {
      drive.remote = _backup(row);
      await expectLater(sync.syncNotes(), throwsStateError);
    }
    expect(drive.uploads, 0);
    expect(notes.rows.last.userId, 'B');
  });

  patrolTest('permanent deletion survives a stale backup, restart and a different account backup', ($) async {
    drive.remote = _backup(notes.rows.first);
    await service.permanentDeleteNote(1);
    final backup = service.exportAllToJson();
    expect(backup['deletedSyncIds'], isEmpty);
    expect(backup['deletedSyncIdsByOwner'], {
      'A': ['sync-1'],
    });
    final reopened = NoteService(noteRepository: notes, folderRepository: _Folders(), driveService: drive);
    await reopened.loadTombstonesFromDisk();
    sync = GoogleDriveSyncService(driveService: drive, noteService: reopened);
    await sync.syncNotes();
    expect(drive.remote!['notes'], isEmpty);
    expect(drive.remote!['deletedSyncIds'], ['sync-1']);
    drive.currentUser = _Account('B');
    drive.remote = null;
    await sync.syncNotes();
    expect(drive.remote!['deletedSyncIds'], isEmpty);
    expect((drive.remote!['notes'] as List).single['userId'], 'B');
  });

  patrolTest('anonymous notes retain edit time when assigned on first sync', ($) async {
    final anonymous = _note(3, 'A')..userId = null;
    notes.rows.add(anonymous);
    await sync.syncNotes();
    expect(anonymous.userId, 'A');
    expect(anonymous.updatedAt, DateTime.utc(2025));
    expect((drive.remote!['notes'] as List).map((row) => row['syncId']), ['sync-1', 'sync-3']);
  });

  patrolTest('remote trash and explicit restore converge and repeated sync keeps the restore', ($) async {
    drive.remote = _backup(
      _note(1, 'A')
        ..isDeleted = true
        ..deletedAt = DateTime.utc(2026)
        ..updatedAt = DateTime.utc(2026),
    );
    await sync.syncNotes();
    expect(notes.rows.first.isDeleted, isTrue);
    await service.restoreNoteFromTrash(1);
    notes.rows.first.updatedAt = DateTime.utc(2027);
    await sync.syncNotes();
    await sync.syncNotes();
    expect((drive.remote!['notes'] as List).single['isDeleted'], isFalse);
    expect(notes.rows.first.isDeleted, isFalse);
  });

  patrolTest('remote markers suppress stale uploads only for the owning account', ($) async {
    drive.remote = {
      'notes': [],
      'folders': [],
      'deletedSyncIds': ['sync-1'],
    };
    await sync.syncNotes();
    expect(drive.remote!['notes'], isEmpty);
    drive.remote = _backup(_note(1, 'A'));
    await sync.syncNotes();
    expect(drive.remote!['notes'], isEmpty);
    expect(drive.remote!['deletedSyncIds'], ['sync-1']);
    expect(notes.rows.last.userId, 'B');
    expect(notes.getNoteBySync('sync-1'), isNotNull, reason: 'A remote marker cannot erase local content');
  });

  patrolTest('import legacy formatted note, reopen the service and replay without duplicating it', ($) async {
    final legacy = _note(9, 'A').toJson()
      ..['userId'] = null
      ..['syncId'] = null;
    drive.remote = {
      'notes': [legacy],
      'folders': [],
    };
    await sync.syncNotes();
    final imported = notes.rows.last;
    expect(imported.id, isNot(9));
    expect(imported.userId, 'A');
    expect(imported.contentJson, legacy['contentJson']);
    expect(imported.syncId, isNotEmpty);
    final reopened = NoteService(noteRepository: notes, folderRepository: _Folders(), driveService: drive);
    await GoogleDriveSyncService(driveService: drive, noteService: reopened).syncNotes();
    expect(notes.rows.length, 3);
    expect(notes.rows.last.syncId, imported.syncId);
    expect((drive.remote!['notes'] as List).length, 2);
  });

  patrolTest('legacy markers are not broadcast to unrelated accounts', ($) async {
    await service.registerPermanentlyDeletedSyncId('legacy-id');
    await sync.syncNotes();
    expect(drive.remote!['deletedSyncIds'], isEmpty);
    drive.remote = _backup(_note(8, 'A')..syncId = 'legacy-id');
    await sync.syncNotes();
    expect(drive.remote!['deletedSyncIds'], ['legacy-id']);
    expect(notes.getNoteBySync('legacy-id'), isNull);
  });
}

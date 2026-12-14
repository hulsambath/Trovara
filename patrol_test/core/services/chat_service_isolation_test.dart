import 'package:flutter_test/flutter_test.dart';
import 'package:trovara/core/repository/interfaces/chat_message_repository.dart';
import 'package:trovara/core/repository/interfaces/chat_thread_repository.dart';
import 'package:trovara/core/services/chat/chat_service.dart';
import 'package:trovara/models/chat_message.dart';
import 'package:trovara/models/chat_thread.dart';

import '../test_support.dart';

class _StubChatThreadRepository implements IChatThreadRepository {
  int _nextId = 1;
  final List<ChatThread> _threads = [];

  @override
  Future<void> initialize() async {}

  @override
  ChatThread? getThreadById(int id) => _threads.where((t) => t.id == id).firstOrNull;

  @override
  List<ChatThread> getThreadsByNote(int noteId, {String? userId}) =>
      _threads.where((t) => t.noteId == noteId && !t.isDeleted && t.userId == userId).toList();

  @override
  List<ChatThread> getGlobalThreads({String? userId}) =>
      _threads.where((t) => t.type == 'global' && !t.isDeleted && t.userId == userId).toList();

  @override
  List<ChatThread> getAllThreads({String? userId}) =>
      _threads.where((t) => !t.isDeleted && t.userId == userId).toList();

  @override
  Future<ChatThread> createThread({required String type, int? noteId, String? title, String? userId}) async {
    final thread = ChatThread(id: _nextId++, type: type, noteId: noteId, title: title, userId: userId);
    _threads.add(thread);
    return thread;
  }

  @override
  Future<void> updateThread(ChatThread thread) async {}

  @override
  Future<void> upsertThread(ChatThread thread) async {
    _threads.removeWhere((t) => t.id == thread.id);
    _threads.add(thread);
  }

  @override
  Future<void> deleteThread(int id) async => _threads.removeWhere((t) => t.id == id);

  @override
  void addListener(Function() listener) {}

  @override
  void removeListener(Function() listener) {}

  @override
  void dispose() {}
}

class _StubChatMessageRepository implements IChatMessageRepository {
  @override
  Future<void> initialize() async {}

  @override
  List<ChatMessageEntity> getMessagesForThread(int threadId) => [];

  @override
  List<ChatMessageEntity> getRecentMessagesForThread(int threadId, {int limit = 50}) => [];

  @override
  Future<ChatMessageEntity> createMessage(ChatMessageEntity message) async => message;

  @override
  Future<void> updateMessage(ChatMessageEntity message) async {}

  @override
  Future<void> upsertMessage(ChatMessageEntity message) async {}

  @override
  Future<void> deleteMessage(int id) async {}

  @override
  Future<void> deleteMessagesForThread(int threadId) async {}

  @override
  int getMessageCountForThread(int threadId) => 0;

  @override
  void addListener(Function() listener) {}

  @override
  void removeListener(Function() listener) {}

  @override
  void dispose() {}
}

void main() {
  group('ChatService multi-account userId isolation', () {
    late _StubChatThreadRepository threadRepo;
    late ChatService service;

    setUp(() {
      threadRepo = _StubChatThreadRepository();
      service = ChatService(
        threadRepository: threadRepo,
        messageRepository: _StubChatMessageRepository(),
      );
    });

    patrolTest('isolates global and per-note threads across accounts and anonymous', ($) async {
      await service.startGlobalThread(title: 'Anon global', userId: null);
      await service.startGlobalThread(title: 'User A global', userId: 'user-a');
      await service.startGlobalThread(title: 'User B global', userId: 'user-b');
      await service.startPerNoteThread(10, userId: 'user-a');
      await service.startPerNoteThread(10, userId: 'user-b');

      expect(service.getGlobalThreads(userId: null).map((t) => t.title), equals(['Anon global']));
      expect(service.getGlobalThreads(userId: 'user-a').map((t) => t.title), equals(['User A global']));
      expect(service.getGlobalThreads(userId: 'user-b').map((t) => t.title), equals(['User B global']));

      expect(service.getThreadsByNote(10, userId: null), isEmpty);
      expect(service.getThreadsByNote(10, userId: 'user-a').single.userId, 'user-a');
      expect(service.getThreadsByNote(10, userId: 'user-b').single.userId, 'user-b');

      final exportA = service.exportAllToJson(userId: 'user-a');
      final exportedTitlesA = (exportA['threads'] as List).map((t) => (t as Map)['title']).toList();
      expect(exportedTitlesA, contains('User A global'));
      expect(exportedTitlesA, isNot(contains('User B global')));
      expect(exportedTitlesA, isNot(contains('Anon global')));
    });

    patrolTest('claimAnonymousThreadsForUser migrates legacy null-userId threads to signed-in user', ($) async {
      final legacy = await service.startGlobalThread(title: 'Pre-upgrade thread', userId: null);
      expect(service.getGlobalThreads(userId: 'user-a'), isEmpty);

      await service.claimAnonymousThreadsForUser('user-a');

      final migrated = service.getGlobalThreads(userId: 'user-a');
      expect(migrated, hasLength(1));
      expect(migrated.single.id, legacy.id);
      expect(migrated.single.userId, 'user-a');
      expect(service.getGlobalThreads(userId: null), isEmpty);
      expect(service.getGlobalThreads(userId: 'user-b'), isEmpty);
    });

    patrolTest('importAllFromJson claims legacy null-userId thread even when updatedAt matches', ($) async {
      final ts = DateTime.utc(2026, 1, 10, 12, 0, 0);
      await threadRepo.upsertThread(
        ChatThread(id: 7, type: 'global', title: 'Legacy thread', userId: null, createdAt: ts, updatedAt: ts),
      );

      await service.importAllFromJson({
        'threads': [
          {
            'id': 7,
            'type': 'global',
            'title': 'Legacy thread',
            'userId': null,
            'createdAt': ts.toIso8601String(),
            'updatedAt': ts.toIso8601String(),
            'isDeleted': false,
          },
        ],
        'messages': <Map<String, dynamic>>[],
      }, userId: 'user-a');

      final threadsA = service.getGlobalThreads(userId: 'user-a');
      expect(threadsA, hasLength(1));
      expect(threadsA.single.id, 7);
      expect(threadsA.single.userId, 'user-a');
      expect(service.getGlobalThreads(userId: null), isEmpty);
    });
  });
}

import 'package:logger/logger.dart';
import 'package:trovara/core/services/chat/chat_source_service.dart';
import 'package:trovara/models/chat_message.dart';
import 'package:trovara/models/note.dart';

/// Stateless mapping & diagnostic helpers for `ChatViewModel`.
class ChatMessageMapper {
  const ChatMessageMapper._();

  static ChatMessage entityToUiMessage(
    ChatMessageEntity entity,
    ChatSourceService sourceService,
    int? currentThreadNoteId,
  ) => ChatMessage(
    id: entity.id.toString(),
    content: entity.content,
    isUser: entity.role == 'user',
    timestamp: entity.createdAt,
    sourceNotes: sourceService.resolveSourceNotes(entity, currentThreadNoteId),
  );

  static void logSourceDebug(Logger logger, List<Note> notes) {
    if (notes.isEmpty) {
      logger.d('Source debug: no notes resolved');
      return;
    }
    final metadata = notes.map((n) => 'id=${n.id}(len=${n.contentJson.length})').join(', ');
    logger.d('Source debug: resolved ${notes.length} note(s) [$metadata]');
  }

  static bool shouldMarkRagMessageAsError(String message) {
    final normalized = message.toLowerCase();
    return normalized.contains('authentication failed') ||
        normalized.contains('quota exceeded') ||
        normalized.contains('unable to process') ||
        normalized.contains('something went wrong');
  }
}

import 'package:trovara/core/services/ai/_providers/llm_chat_backend.dart';

/// Free-tier on-device chat backend.
///
/// Honest capability stub: no local LLM inference runtime (MediaPipe / LiteRT /
/// llama.cpp) is bundled in `pubspec.yaml` yet. [isInferenceSupported] is
/// `false` so callers and UI can surface exact capabilities without pretending
/// to answer via a misleading placeholder.
class OnDeviceLlmProvider implements LlmChatBackend {
  /// Whether a real on-device LLM inference runtime is bundled and available.
  static const bool isInferenceSupported = false;

  static const String comingSoonAnswer =
      'On-device chat generation is not available yet. Your notes are indexed locally — '
      'add your own API key in AI & Models or upgrade to Pro for full answers.';

  @override
  Future<String> generate({
    required String systemPrompt,
    required List<ChatTurn> history,
    required String userMessage,
  }) async => comingSoonAnswer;

  @override
  Stream<String> generateStream({
    required String systemPrompt,
    required List<ChatTurn> history,
    required String userMessage,
  }) async* {
    yield comingSoonAnswer;
  }
}

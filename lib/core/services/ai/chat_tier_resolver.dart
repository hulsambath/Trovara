import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';

/// Single decision point for chat tier + engine selection.
///
/// Reads [ProAccessService] for entitlement, a BYOK-key presence callback, and
/// an optional user-selected [preferredEngine] so both backend selection and
/// retrieval-depth selection agree (DRY).
class ChatTierResolver extends ChangeNotifier {
  static const String preferredEnginePrefsKey = 'ai_preferred_chat_engine';

  ChatTierResolver({
    required ProAccessService proAccess,
    required bool Function() hasByokKey,
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _proAccess = proAccess,
       _hasByokKey = hasByokKey,
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  final ProAccessService _proAccess;
  final bool Function() _hasByokKey;
  final Future<SharedPreferences> Function() _prefsProvider;

  ChatEngine? _preferredEngine;

  ChatEngine? get preferredEngine => _preferredEngine;

  Future<void> loadPreference() async {
    final prefs = await _prefsProvider();
    final raw = prefs.getString(preferredEnginePrefsKey);
    _preferredEngine = switch (raw) {
      'onDevice' => ChatEngine.onDevice,
      'byokCloud' => ChatEngine.byokCloud,
      'premiumCloud' => ChatEngine.premiumCloud,
      _ => null,
    };
    notifyListeners();
  }

  Future<void> setPreferredEngine(ChatEngine? engine) async {
    _preferredEngine = engine;
    final prefs = await _prefsProvider();
    if (engine == null) {
      await prefs.remove(preferredEnginePrefsKey);
    } else {
      await prefs.setString(preferredEnginePrefsKey, engine.name);
    }
    notifyListeners();
  }

  ChatTier resolveTier() => resolveEngine() == ChatEngine.premiumCloud ? ChatTier.pro : ChatTier.free;

  ChatEngine resolveEngine() {
    switch (_preferredEngine) {
      case ChatEngine.onDevice:
        return ChatEngine.onDevice;
      case ChatEngine.byokCloud:
        if (_hasByokKey()) return ChatEngine.byokCloud;
        break;
      case ChatEngine.premiumCloud:
        if (_proAccess.isProUnlocked) return ChatEngine.premiumCloud;
        break;
      case null:
        break;
    }

    if (_proAccess.isProUnlocked) return ChatEngine.premiumCloud;
    if (_hasByokKey()) return ChatEngine.byokCloud;
    return ChatEngine.onDevice;
  }
}

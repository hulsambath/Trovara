import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/services/billing/i_billing_service.dart';
import 'package:trovara/core/storage/flutter_secure_key_value_store.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';

/// Manages Pro tier entitlement state.
///
/// Entitlements are persisted in [SecureKeyValueStore] rather than trusting
/// plaintext [SharedPreferences] booleans. Legacy [SharedPreferences] flags are
/// only honored if verified against [IBillingService].
class ProAccessService extends ChangeNotifier {
  static final _logger = Logger();

  /// Legacy plaintext key — never trusted without billing verification.
  static const String prefsKey = 'pro_access_unlocked';

  /// Product identifier for Trovara Pro in-app purchase.
  static const String proProductId = 'trovara_pro';

  /// Encrypted key in [SecureKeyValueStore] for verified Pro entitlement.
  static const String secureEntitlementKey = 'pro_access_entitlement_v1';
  static const String _unlockedToken = 'unlocked';

  ProAccessService({
    SecureKeyValueStore? secureStore,
    IBillingService? billingService,
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _secureStore = secureStore ?? FlutterSecureKeyValueStore(),
       _billingService = billingService,
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  final SecureKeyValueStore _secureStore;
  final IBillingService? _billingService;
  final Future<SharedPreferences> Function() _prefsProvider;

  bool _isProUnlocked = false;

  bool get isProUnlocked => _isProUnlocked;

  /// Initialize from [SecureKeyValueStore]. If a legacy plaintext flag exists in
  /// [SharedPreferences] without a secure entry, it is only migrated when
  /// verified via [IBillingService.restorePurchases].
  Future<void> initialize() async {
    _billingService?.setEntitlementUpdateHandler(_onEntitlementUpdated);
    final secureValue = await _readSecureSafely();
    if (secureValue == _unlockedToken) {
      _isProUnlocked = true;
      await _clearLegacyPrefsFlag();
      notifyListeners();
      return;
    }

    final prefs = await _prefsProvider();
    final hasLegacyFlag = prefs.getBool(prefsKey) ?? false;
    if (hasLegacyFlag && _billingService != null && await _billingService.isAvailable()) {
      final result = await _billingService.restorePurchases();
      if (result is BillingSuccess) {
        await _writeSecureSafely(_unlockedToken);
        await _clearLegacyPrefsFlag();
        _isProUnlocked = true;
        notifyListeners();
        return;
      }
    }

    if (hasLegacyFlag) {
      _logger.w('Ignoring unverified legacy Pro flag in SharedPreferences');
      await _clearLegacyPrefsFlag();
    }

    _isProUnlocked = false;
    notifyListeners();
  }

  Future<void> _onEntitlementUpdated(String productId, bool isUnlocked) async {
    if (productId != proProductId) return;
    if (isUnlocked) {
      await unlockPro();
    } else {
      await lockPro();
    }
  }

  /// Reconciles entitlement with the platform billing service when available.
  /// Offline or unavailable billing preserves the current secure-store state.
  Future<bool> reconcileWithBilling() async {
    final billing = _billingService;
    if (billing == null) return _isProUnlocked;
    if (!await billing.isAvailable()) return _isProUnlocked;

    final result = await billing.restorePurchases();
    if (result is BillingSuccess && !_isProUnlocked) {
      await unlockPro();
    } else if (result is BillingError) {
      _logger.w('Pro billing reconciliation deferred: ${result.message}');
    }
    return _isProUnlocked;
  }

  @override
  void dispose() {
    _billingService?.setEntitlementUpdateHandler(null);
    super.dispose();
  }

  /// Unlock Pro tier (called after verified in-app purchase or restore).
  Future<void> unlockPro() async {
    try {
      await _writeSecureSafely(_unlockedToken);
      await _clearLegacyPrefsFlag();
      _isProUnlocked = true;
      notifyListeners();
      _logger.i('Pro tier unlocked');
    } catch (e) {
      _logger.e('Failed to unlock Pro', error: e);
      rethrow;
    }
  }

  /// Lock Pro tier (for testing/debugging).
  Future<void> lockPro() async {
    _isProUnlocked = false;
    await _deleteSecureSafely();
    await _clearLegacyPrefsFlag();
    notifyListeners();
    _logger.i('Pro tier locked');
  }

  /// Check if a specific feature is available.
  bool canAccess(ProFeature feature) => isProUnlocked;

  Future<String?> _readSecureSafely() async {
    try {
      return await _secureStore.read(secureEntitlementKey);
    } on MissingPluginException catch (e) {
      _logger.w('Secure storage unavailable during Pro read: ${e.message}');
      return null;
    }
  }

  Future<void> _writeSecureSafely(String value) async {
    try {
      await _secureStore.write(secureEntitlementKey, value);
    } on MissingPluginException catch (e) {
      _logger.w('Secure storage unavailable during Pro write: ${e.message}');
    }
  }

  Future<void> _deleteSecureSafely() async {
    try {
      await _secureStore.delete(secureEntitlementKey);
    } on MissingPluginException catch (e) {
      _logger.w('Secure storage unavailable during Pro delete: ${e.message}');
    }
  }

  Future<void> _clearLegacyPrefsFlag() async {
    final prefs = await _prefsProvider();
    if (prefs.containsKey(prefsKey)) {
      await prefs.remove(prefsKey);
    }
  }
}

enum ProFeature { bulkAnalysis, citationTracking, export, quizGeneration }

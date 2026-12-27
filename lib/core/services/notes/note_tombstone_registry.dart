import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Internal helper for [NoteService]. Do not import from outside `lib/core/services/notes/`.
///
/// Persistent registry of permanently-deleted note syncIds (tombstones).
/// Other devices use this list to skip re-importing notes that were
/// intentionally deleted on any device.
///
/// Backed by SharedPreferences with an in-memory cache so synchronous
/// `contains` checks during import loops don't need to await disk reads.
class NoteTombstoneRegistry {
  static const _kKey = 'permanentlyDeletedSyncIds';

  final Logger _logger;
  final Set<String> _cache = {};
  final Map<String, Set<String>> _byOwner = {};
  Future<void>? _loading;

  NoteTombstoneRegistry({Logger? logger}) : _logger = logger ?? Logger();

  /// Populate the cache from SharedPreferences. Idempotent.
  ///
  /// Awaited at app startup so the cache is ready for synchronous
  /// `contains` checks during the first import.
  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final scoped = prefs.getString('${_kKey}ByOwner');
      if (scoped != null) {
        final map = jsonDecode(scoped) as Map<String, dynamic>;
        for (final entry in map.entries) {
          _byOwner[entry.key] = (entry.value as List).cast<String>().toSet();
        }
      }
      final raw = prefs.getString(_kKey);
      if (raw != null && raw.isNotEmpty) {
        final list = (jsonDecode(raw) as List).cast<String>();
        _cache.addAll(list);
      }
    } catch (e) {
      _loading = null;
      _logger.w('Failed to load tombstones from disk');
      rethrow;
    }
  }

  // Legacy IDs have no reliable owner. Never broadcast the entire legacy list.
  bool contains(String syncId, {String? owner}) =>
      _cache.contains(syncId) || (_byOwner[owner]?.contains(syncId) ?? false);

  Set<String> forOwner(String owner) => {...?_byOwner[owner]};

  List<String> asList() => _cache.toList();

  Map<String, List<String>> exportByOwner() => _byOwner.map((key, value) => MapEntry(key, value.toList()));

  Future<void> add(String syncId, {String? owner}) => addAll([syncId], owner: owner);

  Future<void> addAll(Iterable<String> newIds, {String? owner}) async {
    await load();
    final prefs = await SharedPreferences.getInstance();
    final ids = owner == null ? _cache : _byOwner.putIfAbsent(owner, () => <String>{});
    ids.addAll(newIds);
    final saved = owner == null
        ? await prefs.setString(_kKey, jsonEncode(_cache.toList()))
        : await prefs.setString('${_kKey}ByOwner', jsonEncode(exportByOwner()));
    if (!saved) throw StateError('Could not persist deleted note IDs');
  }
}

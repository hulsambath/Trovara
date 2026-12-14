import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/storage/preference_storage/base_storage.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';
import 'package:trovara/core/storage/storage_adapter/base_storage_adapter.dart';
import 'package:trovara/core/storage/storage_adapter/secure_storage_adapter.dart';

/// Base class for [BaseStorage] entries persisted in encrypted secure storage.
abstract class SecureStorage<T> extends BaseStorage<T> {
  SecureStorage({SecureKeyValueStore? secureStore}) : _secureStore = secureStore;

  final SecureKeyValueStore? _secureStore;

  @override
  Future<BaseStorageAdapter<T>> get adapter async =>
      SecureStorageAdapter<T>(_secureStore ?? ServiceLocator().secureKeyValueStore);
}

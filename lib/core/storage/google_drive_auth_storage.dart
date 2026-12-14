import 'preference_storage/secure_storage.dart';

class GoogleDriveSignedInStorage extends SecureStorage<bool> {
  GoogleDriveSignedInStorage({super.secureStore});
}

class GoogleDriveAccountEmailStorage extends SecureStorage<String> {
  GoogleDriveAccountEmailStorage({super.secureStore});
}

class GoogleDriveAccountIdStorage extends SecureStorage<String> {
  GoogleDriveAccountIdStorage({super.secureStore});
}

class GoogleDriveAccountNameStorage extends SecureStorage<String> {
  GoogleDriveAccountNameStorage({super.secureStore});
}

class GoogleDriveAccountPhotoUrlStorage extends SecureStorage<String> {
  GoogleDriveAccountPhotoUrlStorage({super.secureStore});
}

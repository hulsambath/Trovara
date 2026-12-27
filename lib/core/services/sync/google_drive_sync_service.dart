import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/services/auth/google_drive_service.dart';
import 'package:trovara/core/services/notes/note_service.dart';
import 'package:trovara/widgets/nm_loading_overlay.dart';
import 'package:trovara/widgets/nm_toast.dart';

/// Service for handling Google Drive synchronization operations
class GoogleDriveSyncService {
  final GoogleDriveService _driveService;
  final NoteService _noteService;
  final Logger _logger = Logger();

  GoogleDriveSyncService({GoogleDriveService? driveService, NoteService? noteService})
    : _driveService = driveService ?? ServiceLocator().googleDriveService,
      _noteService = noteService ?? ServiceLocator().noteService;

  /// Shared by sign-in backup and manual sync. Returns whether a backup existed.
  Future<bool> syncNotes() async {
    final owner = _driveService.currentUser?.id;
    if (owner == null || owner.isEmpty) throw StateError('Sign in before syncing');
    void checkAccount() {
      if (_driveService.currentUser?.id != owner) throw StateError('Account changed during sync');
    }

    await _assignUserIdToAnonymousNotes(owner);
    checkAccount();
    const file = 'trovara_backup.json';
    const networkTimeout = Duration(seconds: 30);
    final remote = await _driveService.downloadJsonFromAppData(file).timeout(networkTimeout);
    checkAccount();
    final merged = await _noteService.driveSnapshot(owner, remote);
    checkAccount();
    if (remote != null) {
      await _noteService.importAllFromJson(merged, source: 'google-drive-sync').timeout(const Duration(minutes: 1));
      checkAccount();
      await _reconcileTrashState(merged);
      checkAccount();
      // Backup data alone must never authorize permanent Drive file deletion.
      // Explicit trash operations handle the file. Here only the snapshot changes.
    }
    await _driveService.uploadJsonToAppData(fileName: file, json: merged).timeout(networkTimeout);
    checkAccount();
    return remote != null;
  }

  Future<SyncResult> syncWithGoogleDrive() async {
    try {
      final hadBackup = await syncNotes();
      // Sync chat history (non-blocking; errors logged but don't fail the overall sync)
      try {
        await ServiceLocator().chatDriveSyncService.syncChatWithGoogleDrive();
        _logger.i('Chat history sync completed as part of Drive sync');
      } catch (e) {
        _logger.w('Chat history sync failed (non-fatal): $e');
      }

      if (hadBackup) {
        return SyncResult.success('Synced notes and chat with Google Drive');
      } else {
        return SyncResult.success('Backed up notes and chat to Google Drive');
      }
    } catch (e) {
      // Handle different types of errors with more specific messages
      String errorMessage = _getErrorMessage(e);
      return SyncResult.error(errorMessage);
    }
  }

  /// Handles authentication and syncs data with Google Drive
  ///
  /// This method ensures the user is signed in before attempting to sync.
  /// After successful sign-in, assigns the Google account ID to all notes
  /// that don't yet have a userId (anonymous notes become owned).
  Future<SyncResult> syncWithAuthentication() async {
    try {
      // Handle authentication - sign in if not signed in, or re-authenticate if needed
      if (!_driveService.isSignedIn) {
        await _driveService.signIn();
      }

      return await syncWithGoogleDrive();
    } catch (e) {
      String errorMessage = _getErrorMessage(e);
      return SyncResult.error(errorMessage);
    }
  }

  /// Assigns the Google account ID to all notes that have no userId.
  ///
  /// When a user first syncs with Google Drive, their existing local notes
  /// (created anonymously) are claimed by setting userId to the Google
  /// account `sub` identifier.
  Future<void> _assignUserIdToAnonymousNotes(String googleAccountId) async {
    try {
      final allNotes = _noteService.notes + _noteService.deletedNotes;
      int assigned = 0;
      for (final note in allNotes) {
        if (note.userId == null) {
          if (_driveService.currentUser?.id != googleAccountId) throw StateError('Account changed during sync');
          note.userId = googleAccountId;
          await _noteService.updateNote(note, skipEmbeddingRefresh: true, preserveTimestamps: true);
          assigned++;
        }
      }
      if (assigned > 0) {
        _logger.i('Assigned ownership to $assigned anonymous notes');
      }
    } catch (e) {
      _logger.w('Error assigning ownership to anonymous notes');
      rethrow;
    }
  }

  /// Reconcile local trash state with Drive state during sync.
  ///
  /// This ensures that Drive's trash state (isDeleted, deletedAt) is reflected
  /// locally after sync. Drive is always the source of truth.
  Future<void> _reconcileTrashState(Map<String, dynamic> mergedData) async {
    try {
      final notes = mergedData['notes'] as List<dynamic>? ?? [];
      for (final noteJson in notes) {
        final noteData = noteJson as Map<String, dynamic>;
        await _noteService.reconcileTrashStateWithDrive(noteData);
      }
      _logger.i('Trash state reconciliation complete');
    } catch (e) {
      _logger.w('Error during trash state reconciliation: $e');
      // Don't throw - this is optional reconciliation
    }
  }

  /// Gets a user-friendly error message from an exception
  String _getErrorMessage(dynamic e) {
    if (e.toString().contains('401') || e.toString().contains('authentication')) {
      return 'Authentication failed. Please try signing in again.';
    } else if (e.toString().contains('403') || e.toString().contains('permission')) {
      return 'Access denied. Please check your Google Drive permissions.';
    } else if (e.toString().contains('network') ||
        e.toString().contains('connection') ||
        e.toString().contains('timeout')) {
      return 'Network error. Please check your internet connection.';
    } else if (e.toString().contains('cancelled') || e.toString().contains('user_cancelled')) {
      return 'Sync was cancelled.';
    } else if (e.toString().contains('quota') || e.toString().contains('storage')) {
      return 'Google Drive storage quota exceeded. Please free up space.';
    } else {
      // Extract the most relevant part of the error message
      final errorParts = e.toString().split(':');
      final lastPart = errorParts.last.trim();
      return 'Sync failed: ${lastPart.length > 50 ? '${lastPart.substring(0, 50)}...' : lastPart}';
    }
  }

  /// Shows a loading overlay while executing a sync operation
  ///
  /// This method provides a consistent UI experience for sync operations
  Future<SyncResult> syncWithLoadingOverlay(BuildContext context) async =>
      await NmLoadingOverlay.showSync(context, () async => await syncWithAuthentication());

  /// Shows a toast message based on sync result
  void showSyncResultToast(BuildContext context, SyncResult result) {
    if (result.isSuccess) {
      NmToast.success(context, result.message);
    } else {
      NmToast.error(context, result.message);
    }
  }
}

/// Result of a sync operation
class SyncResult {
  final bool isSuccess;
  final String message;

  const SyncResult._(this.isSuccess, this.message);

  /// Creates a successful sync result
  factory SyncResult.success(String message) => SyncResult._(true, message);

  /// Creates an error sync result
  factory SyncResult.error(String message) => SyncResult._(false, message);
}

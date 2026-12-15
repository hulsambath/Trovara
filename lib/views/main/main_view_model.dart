import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:trovara/core/base/base_view_model.dart';
import 'package:trovara/core/services/pro/pro_access_service.dart';
import 'package:trovara/views/notes/notes_view_model.dart';

class MainViewModel extends BaseViewModel {
  MainViewModel({ProAccessService? proAccess}) : _proAccess = proAccess;

  final ProAccessService? _proAccess;

  void newNote(BuildContext context) {
    context.push('/note');
  }

  void onTabTap(BuildContext context, int index) {
    if (index == 0) {
      NotesViewModel.instance?.scrollToTop();
    }
  }

  void onAppResumed() {
    final proAccess = _proAccess;
    if (proAccess == null || proAccess.isProUnlocked) return;
    if (!Platform.isAndroid) return;
    unawaited(proAccess.reconcileWithBilling().catchError((_) => false));
  }
}

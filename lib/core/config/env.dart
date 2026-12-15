import 'package:flutter/foundation.dart';

/// Build-time settings, from `--dart-define-from-file=env/erp.json` (see env/erp.example.json).
abstract final class Env {
  /// The central ERP's origin only, e.g. https://erp.infracore-tech.com; paths are in ErpEndpoints.
  static const erpBaseUrl = String.fromEnvironment('ERP_BASE_URL');

  /// The app's token for the central ERP only; never sent to a society's own server.
  // Note: anything built into the APK can be read out of it; this identifies the app, it is not a user secret.
  static const erpApiToken = String.fromEnvironment('ERP_API_TOKEN');

  /// The ERP project this app serves (3 = Infrasure): a client of any other project, or of none, is "not found".
  /// Set PROJECT_ID in env/erp.json to build the app for another project.
  static const projectId = String.fromEnvironment('PROJECT_ID', defaultValue: '3');

  static bool get ready => erpBaseUrl.isNotEmpty && erpApiToken.isNotEmpty;

  /// In debug, stops at once with how to fix a build made without the env file. A release build without it reaches
  /// the ERP unauthorised and tells the user the app needs an update.
  static void check() {
    if (kDebugMode && !ready) {
      throw StateError('ERP_BASE_URL / ERP_API_TOKEN not set. Run with --dart-define-from-file=env/erp.json (copy env/erp.example.json).');
    }
  }
}

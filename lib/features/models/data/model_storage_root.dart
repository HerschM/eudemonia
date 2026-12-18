import 'dart:io' show Platform;

import 'package:path_provider/path_provider.dart';

/// The folder the model files are stored in, the one native code downloads them into: every file is
/// at this path plus its relative path (`ModelFileSpec.relativePath`).
///
/// Android: the app's external files folder, the root of the Kotlin `ModelDownloadCoordinator`.
/// iOS: `Application Support/models`, the root of the Swift `EudaeModelFiles` (the system has no
/// external files folder there; the folder is kept out of backups by native code).
///
/// `null` when the system cannot name the folder.
Future<String?> modelStorageRootPath() => modelStorageRootPathFor(
      isIOS: Platform.isIOS,
      externalFilesPath: () async => (await getExternalStorageDirectory())?.path,
      applicationSupportPath: () async => (await getApplicationSupportDirectory()).path,
    );

/// [modelStorageRootPath] with the platform and the two system folders given, so the rule is tested
/// without a phone. Only the folder of the platform at hand is asked for: the other one throws there.
Future<String?> modelStorageRootPathFor({
  required bool isIOS,
  required Future<String?> Function() externalFilesPath,
  required Future<String> Function() applicationSupportPath,
}) async {
  if (!isIOS) return externalFilesPath();
  return '${await applicationSupportPath()}/$iosModelsFolderName';
}

/// The folder under Application Support on iOS; the same name as in `EudaeModelFiles.swift`.
const String iosModelsFolderName = 'models';

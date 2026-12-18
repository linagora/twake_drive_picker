import 'package:twake_drive_picker/src/entity/workplace_intent.dart';

class DriveUploadFile {
  const DriveUploadFile({
    required this.path,
    required this.name,
    required this.mimeType,
    required this.folderId,
  });

  final String path;
  final String name;
  final String mimeType;
  final String folderId;
}

class DriveRunTimeouts {
  const DriveRunTimeouts({
    this.ready = const Duration(seconds: 120),
    this.idle = const Duration(seconds: 60),
  });

  final Duration ready;
  final Duration idle;
}

sealed class DriveUploadOutcome {
  const DriveUploadOutcome();
}

final class DriveUploadSaved extends DriveUploadOutcome {
  const DriveUploadSaved({required this.fileId, required this.name});

  final String fileId;
  final String name;
}

final class DriveUploadFailed extends DriveUploadOutcome {
  const DriveUploadFailed(this.failure);

  final DriveUploadFailure failure;
}

final class DriveUploadUnknown extends DriveUploadOutcome {
  const DriveUploadUnknown();
}

enum DriveUploadFailure {
  fileUnreadable,
  tooLarge,
  pageLoad,
  readyTimeout,
  idleTimeout,
  rendererGone,
  driveFull,
  rejected,
  cancelled,
}

abstract interface class DriveUploadRun {
  Future<DriveUploadOutcome> get outcome;

  Future<void> cancel();
}

abstract interface class DriveHeadlessUploader {
  DriveUploadRun start(
    WorkplaceIntent intent,
    DriveUploadFile file, {
    DriveRunTimeouts timeouts = const DriveRunTimeouts(),
  });
}

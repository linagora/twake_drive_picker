import 'package:twake_drive_picker/src/domain/state/workplace_state.dart';
import 'package:dartz/dartz.dart';
import 'package:twake_drive_picker/src/entity/drive_file_action.dart';
import 'package:twake_drive_picker/src/entity/workplace_intent.dart';
import 'package:twake_drive_picker/src/entity/workplace_intent_access_mode.dart';
import 'package:twake_drive_picker/src/entity/workplace_intent_config.dart';
import 'package:twake_drive_picker/src/domain/repository/workplace_repository.dart';
import 'package:twake_drive_picker/src/domain/state/workplace_intent_state.dart';

class CreateDriveIntentInteractor {
  final WorkplaceRepository _repository;

  CreateDriveIntentInteractor(this._repository);

  Future<WorkplaceIntent> createFileAction(
    Uri platformUrl,
    WorkplaceIntentAccessMode accessMode,
    DriveFileAction action,
  ) => _repository.createFileActionIntent(
    platformUrl: platformUrl,
    accessMode: accessMode,
    action: action,
  );

  Stream<Either<Failure, Success>> execute(
    Uri platformUrl,
    WorkplaceIntentAccessMode accessMode, {
    required WorkplaceIntentConfig config,
  }) async* {
    try {
      yield Right(CreatingWorkplaceIntent());
      final intent = await _repository.createIntent(
        platformUrl: platformUrl,
        accessMode: accessMode,
        config: config,
      );
      yield Right(CreateWorkplaceIntentSuccess(intent));
    } catch (e) {
      yield Left(CreateWorkplaceIntentFailure(exception: e));
    }
  }
}

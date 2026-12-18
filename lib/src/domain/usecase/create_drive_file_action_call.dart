import '../../entity/bridge_policy.dart';
import '../../entity/drive_file_action.dart';
import '../../entity/workplace_access_mode.dart';
import '../../entity/workplace_intent.dart';
import 'create_drive_intent_interactor.dart';
import 'workplace_call.dart';

class CreateDriveFileActionCall extends WorkplaceCall<WorkplaceIntent> {
  final CreateDriveIntentInteractor _interactor;
  final Uri _platformUrl;
  final DriveFileAction _action;

  const CreateDriveFileActionCall(
    this._interactor,
    this._platformUrl,
    this._action,
  );

  @override
  BridgePolicy get bridgePolicy => BridgePolicy.bearerReplay;

  @override
  Future<WorkplaceIntent> call(WorkplaceAccessMode accessMode) =>
      _interactor.createFileAction(_platformUrl, accessMode, _action);
}

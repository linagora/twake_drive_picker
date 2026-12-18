import '../../entity/drive_file_action.dart';
import '../../entity/workplace_intent.dart';
import '../../entity/workplace_access_mode.dart';
import '../../entity/workplace_intent_config.dart';

abstract class WorkplaceDataSource {
  Future<WorkplaceIntent> createIntent({
    required Uri platformUrl,
    required WorkplaceAccessMode accessMode,
    required WorkplaceIntentConfig config,
  });
  Future<WorkplaceIntent> createFileActionIntent({
    required Uri platformUrl,
    required WorkplaceAccessMode accessMode,
    required DriveFileAction action,
  });
  Future<String> exchangeToken(Uri platformUrl, String oidcIdToken);
}

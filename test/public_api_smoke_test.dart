import 'package:flutter_test/flutter_test.dart';
import 'package:twake_drive_picker/twake_drive_picker.dart';

/// Locks the export surface of the barrel: Tmail imports it, so removing or
/// renaming a symbol here is a breaking change. Adding one is fine.
void main() {
  test('barrel exports every public type', () {
    final types = <Type>[
      BearerTokenAccessMode,
      BridgeAccessMode,
      BridgePolicy,
      CozyBridge,
      CreateDriveIntentCall,
      CreateDriveIntentInteractor,
      CreateWorkplaceIntentFailure,
      CreateWorkplaceIntentSuccess,
      CreatingWorkplaceIntent,
      DriveDocument,
      DriveDocumentThumbnail,
      DriveDownloadInsecureLinkException,
      DriveDownloadNullAttachmentException,
      DriveFileProgressCallback,
      DriveIconButtonBuilder,
      DriveIconButtonSpec,
      DriveIntentErrorException,
      DriveIntentImageAssets,
      DriveIntentLoader,
      DriveIntentMessageHandlerMixin,
      DriveIntentNoValidDocumentException,
      DriveIntentPageLoadException,
      DriveIntentSkeletonLoader,
      DriveIntentTimeoutException,
      DriveIntentWebViewModal,
      DriveIntentWebViewModalShell,
      DriveOriginValidator,
      DriveOversizeUploadCall,
      DrivePickFailure,
      DrivePickOutcome,
      DrivePickOutcomeCancelled,
      DrivePickOutcomeFailed,
      DrivePickOutcomePicked,
      DrivePickResult,
      DrivePickState,
      DrivePickSuccess,
      DrivePickerLocalizations,
      DrivePickerPlatform,
      DrivePickerSession,
      DrivePickerSessionResolver,
      DrivePickerSessionSnapshot,
      DrivePickerStateMixin,
      DriveSharedFile,
      DriveUploadedFile,
      ExchangeDriveTokenInteractor,
      ExchangeWorkplaceTokenFailure,
      ExchangeWorkplaceTokenSuccess,
      ExchangingWorkplaceToken,
      Failure,
      FeatureFailure,
      FetchDriveIntentCallback,
      LoadingState,
      MobileDriveOriginValidator,
      NoopWorkplaceLogger,
      OidcRefreshTrigger,
      OnPickDriveCallback,
      StopWindowMessageListener,
      Success,
      UIState,
      UploadDriveFileInteractor,
      WebDriveOriginValidator,
      WindowMessageCallback,
      WorkplaceAccessMode,
      WorkplaceAccessModeRunner,
      WorkplaceAction,
      WorkplaceActionConfig,
      WorkplaceActionConfigRequest,
      WorkplaceCall,
      WorkplaceConfig,
      WorkplaceCreateIntentException,
      WorkplaceDataRequestType,
      WorkplaceDataSource,
      WorkplaceDataSourceImpl,
      WorkplaceDocType,
      WorkplaceDriveDataSource,
      WorkplaceDriveDataSourceImpl,
      WorkplaceExchangeTokenException,
      WorkplaceExchangeTokenRequest,
      WorkplaceExchangeTokenResponse,
      WorkplaceExchangeType,
      WorkplaceFileAttributesResponse,
      WorkplaceFileDataResponse,
      WorkplaceFilePickerConfigRequest,
      WorkplaceFileResponse,
      WorkplaceIntent,
      WorkplaceIntentAccessMode,
      WorkplaceIntentAttributesRequest,
      WorkplaceIntentAttributesResponse,
      WorkplaceIntentCancelMessage,
      WorkplaceIntentConfig,
      WorkplaceIntentDataRequest,
      WorkplaceIntentDataResponse,
      WorkplaceIntentDoneMessage,
      WorkplaceIntentErrorMessage,
      WorkplaceIntentLinksResponse,
      WorkplaceIntentMessage,
      WorkplaceIntentMetaResponse,
      WorkplaceIntentReadyMessage,
      WorkplaceIntentReadyToUseMessage,
      WorkplaceIntentRequest,
      WorkplaceIntentResponse,
      WorkplaceIntentServiceResponse,
      WorkplaceIntentUnknownMessage,
      WorkplaceLogger,
      WorkplaceMagicFolder,
      WorkplaceNoIntentClientException,
      WorkplacePermission,
      WorkplacePermissionAttributesRequest,
      WorkplacePermissionAttributesResponse,
      WorkplacePermissionDataRequest,
      WorkplacePermissionDataResponse,
      WorkplacePermissionRequest,
      WorkplacePermissionResponse,
      WorkplacePermissionRuleRequest,
      WorkplacePermissionSetRequest,
      WorkplaceRepository,
      WorkplaceRepositoryImpl,
      WorkplaceRequestBody,
      WorkplaceRequestContext,
      WorkplaceRequestExecutor,
      WorkplaceRequestRoute,
      WorkplaceRequestTransfer,
      WorkplaceShortcodesResponse,
      WorkplaceTheme,
      WorkplaceThemeConfigRequest,
      WorkplaceThemeType,
      WorkplaceUploadCancelledException,
      WorkplaceUploadFileSpec,
      WorkplaceUploadSource,
      WorkplaceUploadTransfer,
      WorkplaceUploadType,
    ];
    // Compiling the list is the check; function typedefs share a runtime type.
    expect(types, isNotEmpty);
  });

  test('barrel exports the public functions', () {
    final functions = <Object>[
      createWorkplaceDio,
      lookupDrivePickerLocalizations,
      parseWorkplaceIntentMessage,
      isValidDriveClient,
      tryGetUriOrigin,
      defaultDriveIconButtonBuilder,
      resolveDrivePickerLocalizations,
    ];
    expect(functions, hasLength(7));
  });

  test('barrel also exports what 0.2.0 adds', () {
    final added = <Object>[
      CozyBridgeTransport,
      UnsupportedCozyBridgeTransport,
      DriveIntentWebView,
      WorkplaceFilePickerTab,
      drivePickOutcomeOfMessage,
    ];
    expect(added, hasLength(5));
  });

  test('barrel exports the UPLOAD intent', () {
    final added = <Object>[
      CreateDriveFileActionCall,
      DriveFileAction,
      DriveHeadlessUploader,
      DriveRunTimeouts,
      DriveUploadFailed,
      DriveUploadFailure,
      DriveUploadFile,
      DriveUploadOutcome,
      DriveUploadRun,
      DriveUploadSaved,
      DriveUploadUnknown,
      HeadlessWebViewDriveUploader,
    ];
    expect(added, hasLength(12));
  });

  test('barrel exports the MOVE intent', () {
    final added = <Object>[
      DriveMoveCancelled,
      DriveMoveFailed,
      DriveMoveOutcome,
      DriveMoveUnknown,
      DriveMoveView,
      DriveMoved,
    ];
    expect(added, hasLength(6));
  });

  test('barrel exports the global logger hook', () {
    expect(activeWorkplaceLogger, isA<WorkplaceLogger>());
  });
}

# twake_drive_picker

Flutter SDK for the Twake Workplace (Drive) file-picker intent (`PICK` on
`io.cozy.files`) and the oversize-attachment upload. One package shared by
Twake Chat (mobile) and Twake Mail (web and mobile). It derives from the
`workplace` package of [linagora/tmail-flutter](https://github.com/linagora/tmail-flutter)
(see [NOTICE](NOTICE)).

## Install

```yaml
dependencies:
  twake_drive_picker:
    git:
      url: https://github.com/linagora/twake_drive_picker.git
      ref: v0.2.0
```

Generated files are committed, so the host app needs no `build_runner` step.
Register `...DrivePickerLocalizations.localizationsDelegates` in your
`MaterialApp` (10 locales; unsupported ones fall back to English).

## Usage

Sign-in is the host app's job in every mode: the picker receives an OIDC id
token (or a configured `Dio`) and the platform URL, never runs SSO itself.
Import `package:twake_drive_picker/twake_drive_picker.dart`; `core.dart` is the
UI-free part.

**1. Full UI** (as Tmail): mix `DrivePickerStateMixin` into a `State`, call
`onPickerTap`, get a `DrivePickState` in `pickerOnCallback`.

**2. Embeddable widget** (as Chat): put `DriveIntentWebView` in your own sheet
or route.

```dart
DriveIntentWebView(
  intentLoader: () => createIntent(filePickerConfig), // your SSO + intent
  filePickerConfig: filePickerConfig,
  onResult: (outcome) { /* Picked / Cancelled / Failed */ },
  onClose: () => Navigator.of(sheetContext).pop(),
)
```

**3. Headless**: with `core.dart`, exchange the token, create the intent, open
`intent.intentUrl` in your own WebView and map each page message:

```dart
final outcome = drivePickOutcomeOfMessage(
  WorkplaceIntentMessage.parse(intent.intentId, raw),
); // null while the handshake goes on
```

A complete app is in [`example/`](example); the headless flow is in
[`example/lib/headless_example.dart`](example/lib/headless_example.dart).

### Save a file to Drive (Android and iOS)

The `UPLOAD` intent stores a local file without any UI. Create the intent like a
`PICK` one, then run it:

```dart
final intent = await accessModeRunner.run(
  platformUrl,
  CreateDriveFileActionCall(interactor, platformUrl, DriveFileAction.upload),
);
final run = const HeadlessWebViewDriveUploader().start(
  intent,
  DriveUploadFile(
    path: path,
    name: name,
    mimeType: mimeType,
    folderId: 'io.cozy.apps/chat',
  ),
);
switch (await run.outcome) {
  case DriveUploadSaved(:final fileId, :final name): // stored
  case DriveUploadFailed(:final failure): // nothing was stored
  case DriveUploadUnknown(): // it may be stored: do not send it again by itself
}
```

- `outcome` never completes with an error. `cancel()` ends the run and completes
  once the WebView is closed, or after 5 s: await it on logout, before clearing
  cookies.
- `DriveRunTimeouts` sets how long to wait for the page (`ready`, 120 s) and for
  the next sign of life once it answers (`idle`, 60 s). Past them the run fails
  with `readyTimeout` or `idleTimeout`, or is unknown once the file was sent.
- An `error` of Drive after the send fails with `rejected` only when its status
  is a refusal (4xx, but not 408). Without a status, or with any other, it is
  unknown.
- The whole file stays in the WebView memory until Drive stores it. A file over
  `maxBytes` (`HeadlessWebViewDriveUploader(maxBytes: ...)`, 100 MiB by default)
  fails with `tooLarge` before any byte is read.
- The caller owns the file: keep it until `outcome`, then delete it.
- The package logs nothing about a run. An exception of the intent creation can
  hold the intent URL in its text: log its type only. In debug builds
  `flutter_inappwebview` logs its own events, URLs and file names included, unless
  `PlatformInAppWebViewController.debugLoggingSettings.enabled` is false.

### Move Drive files (Android and iOS)

Create the intent with `DriveFileAction.move`, then show the view in a full page.
Drive shows its folder picker in it:

```dart
DriveMoveView(
  key: ValueKey(intent.intentId),
  intent: intent,
  fileIds: fileIds,
  confirmLabel: confirmLabel, // the text of Drive's confirm button
  onOutcome: (outcome) { /* DriveMoved / DriveMoveCancelled / DriveMoveFailed */ },
  onBusyChanged: (isBusy) { /* block your own close button while true */ },
)
```

- `onOutcome` is called once, and never after the view is disposed. It can still
  come while your page is closing: ignore it then, or you close two pages.
- An intent serves once: a new try needs a new intent, so a new `key`.
- Drive brings its own close and cancel buttons, disabled while it loads and while
  it moves the files. Keep a way to close your page too, and block it while
  `onBusyChanged` says true: a view closed during a move leaves the result
  unknown. It says false again when Drive is done, or when the page is lost, but
  never after the view is disposed. The package sets no limit on it: when Drive
  stays busy for long, let the user close the page and treat the move as unknown.
- In a bottom sheet, set `enableDrag: false`: the sheet takes the vertical drags
  otherwise, and the folder list does not scroll.
- `DriveMoved.path` is the full path of the file, its name included.
- Several files move with one intent. Drive moves them one by one: a failure
  leaves the others moved. `DriveMoved.name` and `DriveMoved.path` are those of
  the first file Drive lists, and `DriveMoved.count` is the number of files it
  lists, which can be fewer than sent.
- `DriveMoveUnknown` is a `DriveMoveFailed`: the page was lost after the file ids
  were sent, so some files may be moved. Match it before `DriveMoveFailed` to
  tell it apart.

## Documentation

- [ADR 1: core / UI split and abstractions](docs/adr/0001-core-ui-split-and-abstractions.md)
- [ADR 2: integrating the picker in an app](docs/adr/0002-integrating-the-picker-in-an-app.md)
  (modes, picker options, required Drive version, errors)
- [CHANGELOG](CHANGELOG.md)

## Develop

```sh
dart run build_runner build --delete-conflicting-outputs   # after changing a model
flutter gen-l10n                                           # after changing an .arb
dart format --set-exit-if-changed lib test example/lib
flutter analyze
flutter test
flutter test --platform chrome
```

## License

GNU Affero General Public License v3.0 (see [LICENSE](LICENSE)), the same as
the upstream project. Extracted as a fresh history: upstream authorship is not
preserved here; see the upstream repository and [NOTICE](NOTICE).

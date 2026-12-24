import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:twake_drive_picker/src/domain/exceptions/workplace_exceptions.dart';
import 'package:twake_drive_picker/src/entity/workplace_intent.dart';
import 'package:twake_drive_picker/src/file_action/drive_upload.dart';
import 'package:twake_drive_picker/src/message/drive_file_action_message.dart';
import 'package:twake_drive_picker/src/picker/drive_origin_validator.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_file_action_scripts.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_intent_shims.dart';
import 'package:twake_drive_picker/src/platform/mobile/mobile_message_gate.dart';

sealed class DriveFileActionEnd {
  const DriveFileActionEnd({required this.sent});

  final bool sent;
}

final class DriveFileActionAnswered extends DriveFileActionEnd {
  const DriveFileActionAnswered(this.message, {required super.sent});

  final DriveFileActionMessage message;
}

final class DriveFileActionCut extends DriveFileActionEnd {
  const DriveFileActionCut(this.failure, {required super.sent});

  final DriveUploadFailure failure;
}

class DriveFileActionSession {
  DriveFileActionSession({
    required this.intent,
    required this.readyTimeout,
    required this.onReady,
    required this.onEnd,
    this.idleTimeout,
    this.onUsable,
    this.onBusyChanged,
  });

  final WorkplaceIntent intent;
  final Duration readyTimeout;
  final Duration? idleTimeout;
  final Future<void> Function() onReady;
  final void Function()? onUsable;
  final void Function(bool isBusy)? onBusyChanged;
  final void Function(DriveFileActionEnd end) onEnd;

  final String _token = base64Encode(
    List.generate(24, (_) => Random.secure().nextInt(256)),
  );
  InAppWebViewController? _controller;
  Timer? _timer;
  bool _ready = false;
  bool _sent = false;
  bool _ended = false;
  bool _busy = false;

  bool get ended => _ended;

  late final String? _origin = intent.intentUrl.isScheme('https')
      ? tryGetUriOrigin(intent.intentUrl)
      : null;

  bool get canOpen => _origin != null && isValidDriveClient(intent.client);

  URLRequest get urlRequest => URLRequest(url: WebUri.uri(intent.intentUrl));

  InAppWebViewSettings get settings => InAppWebViewSettings(
    useShouldOverrideUrlLoading: true,
    useOnRenderProcessGone: true,
  );

  UnmodifiableListView<UserScript> get userScripts => UnmodifiableListView([
    UserScript(
      source: DriveIntentShims.parentPostMessageShimWithToken(_token),
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: true,
    ),
  ]);

  void start() {
    _arm(readyTimeout, DriveUploadFailure.readyTimeout);
    if (!canOpen) scheduleMicrotask(() => cut(DriveUploadFailure.pageLoad));
  }

  void attach(InAppWebViewController controller) {
    _controller = controller;
    final gate = MobileMessageGate(
      currentUrl: () async => (await controller.getUrl())?.uriValue,
      onMessage: _onMessage,
    );
    controller.addJavaScriptHandler(
      handlerName: DriveIntentShims.handlerName,
      callback: (args) async {
        if (args.length == 2 && args.last == _token) await gate.handle(args);
      },
    );
  }

  Future<NavigationActionPolicy> onNavigation(
    InAppWebViewController _,
    NavigationAction action,
  ) async {
    final url = action.request.url?.uriValue;
    final onOrigin = url != null && tryGetUriOrigin(url) == _origin;
    if (onOrigin || !action.isForMainFrame) return NavigationActionPolicy.ALLOW;
    cut(DriveUploadFailure.pageLoad);
    return NavigationActionPolicy.CANCEL;
  }

  void onLoadError(
    InAppWebViewController _,
    WebResourceRequest request,
    WebResourceError error,
  ) {
    if (error.type != WebResourceErrorType.CANCELLED) _onPageError(request);
  }

  void onHttpError(
    InAppWebViewController _,
    WebResourceRequest request,
    WebResourceResponse _,
  ) => _onPageError(request);

  void _onPageError(WebResourceRequest request) {
    if (request.isForMainFrame != false) cut(DriveUploadFailure.pageLoad);
  }

  void onRendererGone() => cut(DriveUploadFailure.rendererGone);

  void _onMessage({required String raw, required String? origin}) {
    if (_ended || origin != _origin) return;
    final message = DriveFileActionMessage.tryParse(intent.intentId, raw);
    switch (message?.event) {
      case null:
        return;
      case DriveFileActionEvent.ready:
        if (!_ready) unawaited(_answerReady());
      case DriveFileActionEvent.readyToUse:
        onUsable?.call();
      case DriveFileActionEvent.hideCross:
        _setBusy(true);
      case DriveFileActionEvent.showCross:
        _setBusy(false);
      case DriveFileActionEvent.result:
        if (_sent) _armIdle();
      case DriveFileActionEvent.done:
        if (_sent) _end(DriveFileActionAnswered(message!, sent: true));
      case DriveFileActionEvent.error || DriveFileActionEvent.cancel:
        _end(DriveFileActionAnswered(message!, sent: _sent));
    }
  }

  Future<void> _answerReady() async {
    _ready = true;
    try {
      await onReady();
    } catch (_) {
      cut(DriveUploadFailure.pageLoad);
    }
  }

  Future<void> evaluate(String body) async {
    if (_ended) throw StateError('the run is over');
    _armIdle();
    final answer = await _controller!.evaluateJavascript(
      source: DriveFileActionScripts.guarded(_origin!, body),
    );
    if (answer == DriveFileActionScripts.ok) return;
    if (answer == DriveFileActionScripts.lost) _sent = false;
    throw DriveIntentPageLoadException('the page did not take the data');
  }

  Future<void> send(String dataStatement) {
    _sent = true;
    return evaluate(
      DriveFileActionScripts.send(dataStatement, client: intent.client!),
    );
  }

  void cut(DriveUploadFailure failure) =>
      _end(DriveFileActionCut(failure, sent: _sent));

  void close() {
    _ended = true;
    _timer?.cancel();
  }

  void _end(DriveFileActionEnd end) {
    if (_ended) return;
    close();
    try {
      _setBusy(false);
    } finally {
      onEnd(end);
    }
  }

  void _setBusy(bool isBusy) {
    if (_busy == isBusy) return;
    _busy = isBusy;
    onBusyChanged?.call(isBusy);
  }

  void _armIdle() => _arm(idleTimeout, DriveUploadFailure.idleTimeout);

  void _arm(Duration? limit, DriveUploadFailure failure) {
    _timer?.cancel();
    _timer = limit == null ? null : Timer(limit, () => cut(failure));
  }
}

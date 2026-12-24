import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:twake_drive_picker/src/entity/workplace_intent.dart';
import 'package:twake_drive_picker/src/file_action/drive_move_outcome.dart';
import 'package:twake_drive_picker/src/message/drive_file_action_message.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_file_action_scripts.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_file_action_session.dart';

class DriveMoveView extends StatefulWidget {
  const DriveMoveView({
    super.key,
    required this.intent,
    required this.fileIds,
    required this.confirmLabel,
    required this.onOutcome,
    this.onBusyChanged,
    this.readyTimeout = const Duration(seconds: 120),
  });

  final WorkplaceIntent intent;
  final List<String> fileIds;
  final String confirmLabel;
  final ValueChanged<DriveMoveOutcome> onOutcome;
  final ValueChanged<bool>? onBusyChanged;
  final Duration readyTimeout;

  @override
  State<DriveMoveView> createState() => _DriveMoveViewState();
}

class _DriveMoveViewState extends State<DriveMoveView> {
  late final DriveFileActionSession _session = DriveFileActionSession(
    intent: widget.intent,
    readyTimeout: widget.readyTimeout,
    onReady: _sendFile,
    onUsable: () => setState(() => _loading = false),
    onBusyChanged: (isBusy) => widget.onBusyChanged?.call(isBusy),
    onEnd: _finish,
  );
  late final Widget _webView = InAppWebView(
    initialUrlRequest: _session.urlRequest,
    initialSettings: _session.settings,
    initialUserScripts: _session.userScripts,
    onWebViewCreated: _session.attach,
    shouldOverrideUrlLoading: _session.onNavigation,
    onReceivedError: _session.onLoadError,
    onReceivedHttpError: _session.onHttpError,
    onRenderProcessGone: (_, _) => _session.onRendererGone(),
    onWebContentProcessDidTerminate: (_) => _session.onRendererGone(),
  );
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _session.start();
  }

  @override
  void dispose() {
    _session.close();
    super.dispose();
  }

  Future<void> _sendFile() => _session.send(
    DriveFileActionScripts.moveData(
      fileIds: widget.fileIds,
      confirmLabel: widget.confirmLabel,
    ),
  );

  void _finish(DriveFileActionEnd end) {
    setState(() {});
    widget.onOutcome(_outcomeOf(end));
  }

  DriveMoveOutcome _outcomeOf(DriveFileActionEnd end) => switch (end) {
    DriveFileActionAnswered(:final message) => switch (message.event) {
      DriveFileActionEvent.done when message.hasFile => DriveMoved(
        name: message.fileName ?? '',
        path: message.filePath ?? '',
        count: message.fileCount,
      ),
      DriveFileActionEvent.done ||
      DriveFileActionEvent.cancel => const DriveMoveCancelled(),
      _ => const DriveMoveFailed(),
    },
    DriveFileActionCut(sent: true) => const DriveMoveUnknown(),
    DriveFileActionCut() => const DriveMoveFailed(),
  };

  @override
  Widget build(BuildContext context) {
    if (_session.ended || !_session.canOpen) return const SizedBox.expand();
    return Stack(
      fit: StackFit.expand,
      children: [
        _webView,
        if (_loading) const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}

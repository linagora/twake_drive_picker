import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:twake_drive_picker/src/entity/workplace_intent.dart';
import 'package:twake_drive_picker/src/file_action/drive_upload.dart';
import 'package:twake_drive_picker/src/message/drive_file_action_message.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_file_action_scripts.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_file_action_session.dart';

class HeadlessWebViewDriveUploader implements DriveHeadlessUploader {
  const HeadlessWebViewDriveUploader({this.maxBytes = defaultMaxBytes});

  static const int defaultMaxBytes = 100 * 1024 * 1024;

  final int maxBytes;

  @override
  DriveUploadRun start(
    WorkplaceIntent intent,
    DriveUploadFile file, {
    DriveRunTimeouts timeouts = const DriveRunTimeouts(),
  }) {
    final run = _HeadlessDriveUploadRun(intent, file, timeouts, maxBytes);
    unawaited(run.open());
    return run;
  }
}

class _HeadlessDriveUploadRun implements DriveUploadRun {
  _HeadlessDriveUploadRun(
    WorkplaceIntent intent,
    this._file,
    DriveRunTimeouts timeouts,
    this._maxBytes,
  ) {
    _session = DriveFileActionSession(
      intent: intent,
      readyTimeout: timeouts.ready,
      idleTimeout: timeouts.idle,
      onReady: _sendFile,
      onEnd: _finish,
    );
  }

  static const int _chunkSize = 1024 * 1024;
  static const Duration _closeLimit = Duration(seconds: 5);

  final DriveUploadFile _file;
  final int _maxBytes;
  final Completer<DriveUploadOutcome> _outcome = Completer();
  late final DriveFileActionSession _session;
  late final Future<void> _closed;
  late final int _length;
  HeadlessInAppWebView? _webView;
  Future<void>? _running;

  @override
  Future<DriveUploadOutcome> get outcome => _outcome.future;

  @override
  Future<void> cancel() {
    _session.cut(DriveUploadFailure.cancelled);
    return _closed.timeout(_closeLimit, onTimeout: () {});
  }

  Future<void> open() async {
    _session.start();
    try {
      _length = await File(_file.path).length();
    } catch (_) {
      return _session.cut(DriveUploadFailure.fileUnreadable);
    }
    if (_length > _maxBytes) return _session.cut(DriveUploadFailure.tooLarge);
    if (_session.ended) return;
    try {
      final webView = _webView = HeadlessInAppWebView(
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
      await (_running = webView.run());
    } catch (_) {
      _session.cut(DriveUploadFailure.pageLoad);
    }
  }

  Future<void> _sendFile() async {
    await _session.evaluate(DriveFileActionScripts.beginFile);
    for (var start = 0; start < _length; start += _chunkSize) {
      final end = min(start + _chunkSize, _length);
      final bytes = await _fromFile(
        (file) => file
            .openRead(start, end)
            .fold(BytesBuilder(copy: false), (all, part) => all..add(part)),
      );
      await _session.evaluate(
        DriveFileActionScripts.pushChunk(bytes.takeBytes()),
      );
    }
    if (await _fromFile((file) => file.length()) != _length) {
      return _session.cut(DriveUploadFailure.fileUnreadable);
    }
    await _session.send(DriveFileActionScripts.uploadData(_file));
  }

  Future<T> _fromFile<T>(Future<T> Function(File file) read) async {
    try {
      return await read(File(_file.path));
    } catch (_) {
      _session.cut(DriveUploadFailure.fileUnreadable);
      rethrow;
    }
  }

  void _finish(DriveFileActionEnd end) {
    _closed = _close();
    _outcome.complete(_outcomeOf(end));
  }

  Future<void> _close() async {
    try {
      await _running;
      await _webView?.dispose();
    } catch (_) {
      return;
    }
  }

  DriveUploadOutcome _outcomeOf(DriveFileActionEnd end) => switch (end) {
    DriveFileActionCut(sent: true) => const DriveUploadUnknown(),
    DriveFileActionCut(:final failure) => DriveUploadFailed(failure),
    DriveFileActionAnswered(:final message) => switch (message.event) {
      DriveFileActionEvent.done => _saved(message),
      DriveFileActionEvent.cancel when end.sent => const DriveUploadUnknown(),
      DriveFileActionEvent.error when message.errorStatus == 413 =>
        const DriveUploadFailed(DriveUploadFailure.driveFull),
      DriveFileActionEvent.error
          when end.sent && !_isRefusal(message.errorStatus) =>
        const DriveUploadUnknown(),
      _ => const DriveUploadFailed(DriveUploadFailure.rejected),
    },
  };

  bool _isRefusal(int? status) =>
      status != null && status >= 400 && status < 500 && status != 408;

  DriveUploadOutcome _saved(DriveFileActionMessage message) {
    final fileId = message.fileId;
    return fileId == null
        ? const DriveUploadUnknown()
        : DriveUploadSaved(
            fileId: fileId,
            name: message.fileName ?? _file.name,
          );
  }
}

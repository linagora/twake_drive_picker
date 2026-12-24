import 'dart:convert';

import 'package:twake_drive_picker/src/file_action/drive_upload.dart';

abstract final class DriveFileActionScripts {
  static const String ok = 'ok';
  static const String lost = 'lost';
  static const String _parts = 'window.__twakeDriveFileParts';

  static String guarded(String origin, String body) =>
      '(function() { '
      "if (location.origin !== ${jsonEncode(origin)}) return '$lost'; "
      "$body return '$ok'; })()";

  static const String beginFile = '$_parts = [];';

  static String pushChunk(List<int> bytes) =>
      "if (!$_parts) return '$lost'; "
      "$_parts.push(Uint8Array.from(atob('${base64Encode(bytes)}'), "
      'function(c) { return c.charCodeAt(0); }));';

  static String uploadData(DriveUploadFile file) =>
      "var parts = $_parts; if (!parts) return '$lost'; delete $_parts; "
      'var data = {progress: true, folderId: ${jsonEncode(file.folderId)}, '
      'files: [new File(parts, ${jsonEncode(file.name)}, '
      '{type: ${jsonEncode(file.mimeType)}})]};';

  static String moveData({
    required List<String> fileIds,
    required String confirmLabel,
  }) {
    final data = jsonEncode({'fileIds': fileIds, 'confirmLabel': confirmLabel});
    return 'var data = $data;';
  }

  static String send(String dataStatement, {required String client}) =>
      "$dataStatement window.dispatchEvent(new MessageEvent('message', "
      '{data: data, origin: ${jsonEncode(client)}, source: window}));';
}

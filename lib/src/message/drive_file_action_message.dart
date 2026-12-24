import 'dart:convert';

enum DriveFileActionEvent {
  ready,
  readyToUse,
  hideCross,
  showCross,
  result,
  done,
  error,
  cancel,
}

class DriveFileActionMessage {
  const DriveFileActionMessage(this.event, this._json);

  final DriveFileActionEvent event;
  final Map<String, dynamic> _json;

  static DriveFileActionMessage? tryParse(String intentId, String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    for (final event in DriveFileActionEvent.values) {
      if (json['type'] == 'intent-$intentId:${event.name}') {
        return DriveFileActionMessage(event, json);
      }
    }
    return null;
  }

  int? get errorStatus {
    final error = _json['error'];
    return error is Map ? int.tryParse('${error['status']}') : null;
  }

  Map<dynamic, dynamic>? get _file {
    final document = _json['document'];
    final file = document is List ? document.firstOrNull : document;
    return file is Map ? file : null;
  }

  bool get hasFile => _file != null;

  int get fileCount {
    final document = _json['document'];
    if (document is List) return document.whereType<Map>().length;
    return document is Map ? 1 : 0;
  }

  String? get fileId => _text(_file?['_id']) ?? _text(_file?['id']);

  String? get fileName => _attribute('name');

  String? get filePath => _attribute('path');

  String? _attribute(String key) {
    final attributes = _file?['attributes'];
    return _text(_file?[key]) ??
        (attributes is Map ? _text(attributes[key]) : null);
  }

  static String? _text(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
}

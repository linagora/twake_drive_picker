import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_drive_picker/src/message/drive_file_action_message.dart';

DriveFileActionMessage? _parse(Map<String, dynamic> json) =>
    DriveFileActionMessage.tryParse('1', jsonEncode(json));

DriveFileActionMessage _done(Object? document) =>
    _parse({'type': 'intent-1:done', 'document': document})!;

DriveFileActionMessage _error(Object? error) =>
    _parse({'type': 'intent-1:error', 'error': error})!;

void main() {
  test('reads every event of its own intent', () {
    for (final event in DriveFileActionEvent.values) {
      expect(_parse({'type': 'intent-1:${event.name}'})?.event, event);
    }
  });

  test('ignores other intents, unknown types and malformed messages', () {
    expect(_parse({'type': 'intent-2:done'}), isNull);
    expect(_parse({'type': 'intent-1:other'}), isNull);
    expect(_parse({'type': 1}), isNull);
    expect(DriveFileActionMessage.tryParse('1', '{broken'), isNull);
    expect(DriveFileActionMessage.tryParse('1', '[]'), isNull);
    expect(DriveFileActionMessage.tryParse('1', 'null'), isNull);
  });

  test('reads a flat file document, alone or first of a list', () {
    const file = {'_id': 'f1', 'name': 'a.pdf', 'path': '/Projects/a.pdf'};
    for (final message in [
      _done(file),
      _done([file]),
    ]) {
      expect(message.hasFile, isTrue);
      expect(message.fileId, 'f1');
      expect(message.fileName, 'a.pdf');
      expect(message.filePath, '/Projects/a.pdf');
    }
  });

  test('counts the files of the document', () {
    const file = {'_id': 'f1', 'name': 'a.pdf'};
    expect(_done(file).fileCount, 1);
    expect(_done([file]).fileCount, 1);
    expect(_done([file, file, 'junk']).fileCount, 2);
    expect(_done(<Object>[]).fileCount, 0);
    expect(_done('junk').fileCount, 0);
  });

  test('reads a JSON:API file document', () {
    final message = _done([
      {
        'id': 'f1',
        'attributes': {'name': 'a.pdf', 'path': '/a.pdf'},
      },
    ]);
    expect(message.fileId, 'f1');
    expect(message.fileName, 'a.pdf');
    expect(message.filePath, '/a.pdf');
  });

  test('has no file id when the document holds no usable one', () {
    for (final document in [
      null,
      <Object>[],
      'f1',
      ['f1'],
      {'name': 'a.pdf'},
      {'_id': ''},
      {'id': 42},
    ]) {
      expect(_done(document).fileId, isNull, reason: '$document');
    }
  });

  test('reads the error status as a number or as text', () {
    expect(_error({'status': 413}).errorStatus, 413);
    expect(_error({'status': '413'}).errorStatus, 413);
    expect(_error({'message': 'no'}).errorStatus, isNull);
    expect(_error('413').errorStatus, isNull);
    expect(_error(null).errorStatus, isNull);
  });
}

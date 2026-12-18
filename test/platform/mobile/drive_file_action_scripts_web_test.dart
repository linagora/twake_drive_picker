@TestOn('chrome')
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_drive_picker/src/file_action/drive_upload.dart';
import 'package:twake_drive_picker/src/platform/mobile/drive_file_action_scripts.dart';

const _file = DriveUploadFile(
  path: '/unused',
  name: 'a "quoted" é\u2028.bin',
  mimeType: 'application/x-"test"',
  folderId: 'io.cozy.apps/"chat"',
);

JSAny? _eval(String source) =>
    globalContext.callMethod<JSAny?>('eval'.toJS, source.toJS);

String _run(String body) =>
    (_eval(
              DriveFileActionScripts.guarded(
                (_eval('location.origin')! as JSString).toDart,
                body,
              ),
            )!
            as JSString)
        .toDart;

Future<Map<String, dynamic>> _received() async {
  final text =
      await (_eval('window.__received')! as JSPromise<JSString>).toDart;
  return jsonDecode(text.toDart) as Map<String, dynamic>;
}

void main() {
  setUp(() {
    _eval('''
      window.__received = new Promise(function(resolve) {
        window.addEventListener('message', function listen(event) {
          if (event.origin !== 'https://chat.example.com/"a"') return;
          window.removeEventListener('message', listen);
          var data = event.data;
          var file = (data.files || [])[0];
          var rest = {origin: event.origin, sameWindow: event.source === window};
          if (!file) return resolve(JSON.stringify(Object.assign(rest, data)));
          file.arrayBuffer().then(function(buffer) {
            resolve(JSON.stringify(Object.assign(rest, {
              progress: data.progress, folderId: data.folderId,
              name: file.name, type: file.type, count: data.files.length,
              bytes: Array.from(new Uint8Array(buffer))
            })));
          });
        });
      });
      undefined
    ''');
  });

  for (final chunks in [
    <List<int>>[],
    [
      List.generate(256, (i) => i),
      [0, 255, 10, 13],
    ],
  ]) {
    test('${chunks.length} chunks reach the page as one File', () async {
      expect(_run(DriveFileActionScripts.beginFile), 'ok');
      for (final chunk in chunks) {
        expect(_run(DriveFileActionScripts.pushChunk(chunk)), 'ok');
      }
      final send = DriveFileActionScripts.send(
        DriveFileActionScripts.uploadData(_file),
        client: 'https://chat.example.com/"a"',
      );
      expect(_run(send), 'ok');

      expect(await _received(), {
        'origin': 'https://chat.example.com/"a"',
        'sameWindow': true,
        'progress': true,
        'folderId': _file.folderId,
        'name': _file.name,
        'type': _file.mimeType,
        'count': 1,
        'bytes': [for (final chunk in chunks) ...chunk],
      });
      expect(_run(send), 'lost');
      expect(_run(DriveFileActionScripts.pushChunk([1])), 'lost');
    });
  }

  test('the move data reaches the page', () async {
    final send = DriveFileActionScripts.send(
      DriveFileActionScripts.moveData(
        fileIds: ['file-"1"', 'file-2'],
        confirmLabel: 'Move "here" é',
      ),
      client: 'https://chat.example.com/"a"',
    );
    expect(_run(send), 'ok');
    expect(await _received(), {
      'origin': 'https://chat.example.com/"a"',
      'sameWindow': true,
      'fileIds': ['file-"1"', 'file-2'],
      'confirmLabel': 'Move "here" é',
    });
  });

  test('a page on another origin runs nothing', () {
    _eval('window.__touched = false');
    final answer = _eval(
      DriveFileActionScripts.guarded(
        'https://drive.example.com',
        'window.__touched = true;',
      ),
    );
    expect((answer! as JSString).toDart, 'lost');
    expect((_eval('window.__touched')! as JSBoolean).toDart, isFalse);
  });
}

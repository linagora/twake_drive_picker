@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_drive_picker/core.dart';
import 'package:twake_drive_picker/ui.dart';

import '../../test_utils/fake_files.dart';
import '../../test_utils/fake_web_view_platform.dart';

const _mb = 1024 * 1024;
const _path = '/tmp/secret.bin';
const _file = DriveUploadFile(
  path: _path,
  name: 'report "é".pdf',
  mimeType: 'application/pdf',
  folderId: 'io.cozy.apps/chat',
);
const _stored = {
  'document': [
    {'_id': 'file-1', 'name': 'report (1).pdf'},
  ],
};

WorkplaceIntent _intent({
  String url = 'https://drive.example.com/intents?id=1',
  String? client = 'https://chat.example.com',
}) => WorkplaceIntent(
  intentId: 'intent-1',
  intentUrl: Uri.parse(url),
  client: client,
);

class _Upload {
  _Upload(this.run) {
    run.outcome.then((outcome) => outcomes.add(outcome));
  }

  final DriveUploadRun run;
  final List<DriveUploadOutcome> outcomes = [];

  DriveUploadOutcome? get outcome => outcomes.singleOrNull;
}

Matcher _failed(DriveUploadFailure failure) =>
    isA<DriveUploadFailed>().having((o) => o.failure, 'failure', failure);

final _unknown = isA<DriveUploadUnknown>();

bool _isSend(String source) => source.contains('dispatchEvent');

void main() {
  late FakeWebViewPlatform platform;
  late FakeFiles files;

  FakeWebView page() => platform.webView;
  int sendCount() => page().sources.where(_isSend).length;

  List<int> pushedBytes() => [
    for (final source in page().sources)
      for (final match in RegExp(r"atob\('([^']*)'\)").allMatches(source))
        ...base64Decode(match[1]!),
  ];

  setUp(() {
    platform = FakeWebViewPlatform();
    InAppWebViewPlatform.instance = platform;
    files = FakeFiles()..contents[_path] = [1, 2, 3];
    IOOverrides.global = files;
  });
  tearDown(() => IOOverrides.global = null);

  Future<_Upload> start(
    WidgetTester tester, {
    WorkplaceIntent? intent,
    DriveRunTimeouts timeouts = const DriveRunTimeouts(),
    int maxBytes = HeadlessWebViewDriveUploader.defaultMaxBytes,
  }) async {
    final upload = _Upload(
      HeadlessWebViewDriveUploader(
        maxBytes: maxBytes,
      ).start(intent ?? _intent(), _file, timeouts: timeouts),
    );
    await tester.pump();
    return upload;
  }

  Future<void> say(
    WidgetTester tester,
    String event, [
    Map<String, dynamic> extra = const {},
  ]) async {
    unawaited(page().say(event, extra: extra));
    await tester.pump();
  }

  Future<_Upload> startAndSend(WidgetTester tester) async {
    final upload = await start(tester);
    await say(tester, 'ready');
    expect(sendCount(), 1);
    expect(upload.outcomes, isEmpty);
    return upload;
  }

  group('a save', () {
    testWidgets('ends saved with the id and name Drive stored', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'done', _stored);

      final saved = upload.outcome! as DriveUploadSaved;
      expect(saved.fileId, 'file-1');
      expect(saved.name, 'report (1).pdf');
      expect(page().disposeCount, 1);
    });

    testWidgets('keeps the asked name when Drive gives none', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'done', {
        'document': {'id': 'file-1'},
      });
      expect((upload.outcome! as DriveUploadSaved).name, _file.name);
    });

    testWidgets('sends the data of the contract with the client as origin', (
      tester,
    ) async {
      await startAndSend(tester).then((upload) => upload.run.cancel());
      final send = page().sources.singleWhere(_isSend);
      expect(send, contains('progress: true'));
      expect(send, contains('folderId: "io.cozy.apps/chat"'));
      expect(send, contains('new File(parts, ${jsonEncode(_file.name)}'));
      expect(send, contains('{type: "application/pdf"}'));
      expect(send, contains('origin: "https://chat.example.com"'));
    });

    testWidgets('guards every script with the intent origin', (tester) async {
      await startAndSend(tester).then((upload) => upload.run.cancel());
      expect(
        page().sources,
        everyElement(
          startsWith(
            '(function() { if (location.origin !== '
            '"https://drive.example.com") return \'lost\';',
          ),
        ),
      );
    });
  });

  group('chunks', () {
    for (final (size, chunks) in [
      (0, 0),
      (1, 1),
      (_mb, 1),
      (_mb + 1, 2),
      (2 * _mb + 5, 3),
    ]) {
      testWidgets('$size bytes go in $chunks chunks', (tester) async {
        final random = Random(size);
        final content = List.generate(size, (_) => random.nextInt(256));
        files.contents[_path] = content;
        final upload = await startAndSend(tester);

        expect(page().sources.length, chunks + 2);
        expect(pushedBytes(), content);
        await say(tester, 'done', _stored);
        expect(upload.outcome, isA<DriveUploadSaved>());
      });
    }

    testWidgets('each chunk waits for the one before', (tester) async {
      files.contents[_path] = List.filled(3 * _mb, 7);
      final upload = await start(tester);
      final first = Completer<String>();
      page().controller.answer = (source) =>
          source.contains('atob') ? first.future : 'ok';
      await say(tester, 'ready');
      expect(page().sources.length, 2);
      expect(files.reads, 1);

      first.complete('ok');
      await tester.pump();
      expect(page().sources.length, 5);
      await upload.run.cancel();
    });

    test('reads a real file and leaves it in place', () async {
      IOOverrides.global = null;
      final directory = await Directory.systemTemp.createTemp('drive_upload');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/data.bin');
      final content = List.generate(_mb + 3, (i) => i % 251);
      await file.writeAsBytes(content);

      final run = const HeadlessWebViewDriveUploader().start(
        _intent(),
        DriveUploadFile(
          path: file.path,
          name: 'data.bin',
          mimeType: 'text/plain',
          folderId: 'folder',
        ),
      );
      while (platform.webViews.isEmpty || page().controller.handlers.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await page().say('ready');
      while (sendCount() == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await page().say('done', extra: _stored);

      expect(await run.outcome, isA<DriveUploadSaved>());
      expect(pushedBytes(), content);
      expect(await file.length(), content.length);
    });
  });

  group('the file', () {
    testWidgets('missing from the start opens no page', (tester) async {
      files.contents.clear();
      final upload = await start(tester);
      expect(upload.outcome, _failed(DriveUploadFailure.fileUnreadable));
      expect(platform.webViews, isEmpty);
    });

    testWidgets('deleted before ready sends nothing', (tester) async {
      final upload = await start(tester);
      files.contents.clear();
      await say(tester, 'ready');
      expect(upload.outcome, _failed(DriveUploadFailure.fileUnreadable));
      expect(sendCount(), 0);
      expect(page().disposeCount, 1);
    });

    testWidgets('shortened before ready sends nothing', (tester) async {
      final upload = await start(tester);
      files.contents[_path] = [1];
      await say(tester, 'ready');
      expect(upload.outcome, _failed(DriveUploadFailure.fileUnreadable));
      expect(sendCount(), 0);
    });
  });

  group('the size limit', () {
    test('is 100 MiB by default', () {
      expect(HeadlessWebViewDriveUploader.defaultMaxBytes, 100 * _mb);
      expect(
        const HeadlessWebViewDriveUploader().maxBytes,
        HeadlessWebViewDriveUploader.defaultMaxBytes,
      );
    });

    testWidgets('fails a larger file as too large, unread and without a page', (
      tester,
    ) async {
      final upload = await start(tester, maxBytes: 2);
      expect(upload.outcome, _failed(DriveUploadFailure.tooLarge));
      expect(files.reads, 0);
      expect(platform.webViews, isEmpty);
    });

    testWidgets('sends a file of exactly the limit', (tester) async {
      final upload = await start(tester, maxBytes: 3);
      await say(tester, 'ready');
      expect(sendCount(), 1);
      expect(pushedBytes(), [1, 2, 3]);
      await say(tester, 'done', _stored);
      expect(upload.outcome, isA<DriveUploadSaved>());
    });
  });

  testWidgets('a file that grew before the send sends nothing', (tester) async {
    final upload = await start(tester);
    files.contents[_path] = [1, 2, 3, 4];
    await say(tester, 'ready');
    expect(upload.outcome, _failed(DriveUploadFailure.fileUnreadable));
    expect(sendCount(), 0);
  });

  group('timeouts', () {
    testWidgets('no ready within the limit fails', (tester) async {
      final upload = await start(tester);
      await tester.pump(const Duration(seconds: 119));
      expect(upload.outcomes, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(upload.outcome, _failed(DriveUploadFailure.readyTimeout));
      expect(page().disposeCount, 1);
    });

    testWidgets('the ready limit is the caller\'s', (tester) async {
      final upload = await start(
        tester,
        timeouts: const DriveRunTimeouts(ready: Duration(seconds: 3)),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(upload.outcome, _failed(DriveUploadFailure.readyTimeout));
    });

    testWidgets('a WebView that never starts still times out', (tester) async {
      final never = Completer<void>();
      platform.onRun = () => never.future;
      final upload = await start(tester);
      await tester.pump(const Duration(seconds: 120));
      expect(upload.outcome, _failed(DriveUploadFailure.readyTimeout));
      expect(page().disposeCount, 0);
      never.complete();
      await tester.pump();
      expect(page().disposeCount, 1);
    });

    testWidgets('silence after the send is unknown, sent once', (tester) async {
      final upload = await startAndSend(tester);
      await tester.pump(const Duration(seconds: 59));
      expect(upload.outcomes, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(upload.outcome, _unknown);
      expect(sendCount(), 1);
      expect(page().disposeCount, 1);
    });

    testWidgets('each progress restarts the idle limit', (tester) async {
      final upload = await startAndSend(tester);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 59));
        await say(tester, 'result', {'index': 0, 'loaded': i, 'total': 5});
      }
      expect(upload.outcomes, isEmpty);
      await tester.pump(const Duration(seconds: 60));
      expect(upload.outcome, _unknown);
    });

    testWidgets('progress of another intent restarts nothing', (tester) async {
      final upload = await startAndSend(tester);
      await tester.pump(const Duration(seconds: 59));
      unawaited(page().say('result', intentId: 'intent-2'));
      await tester.pump(const Duration(seconds: 1));
      expect(upload.outcome, _unknown);
    });

    testWidgets('progress before ready does not cut the ready limit', (
      tester,
    ) async {
      final upload = await start(tester);
      await say(tester, 'result');
      await tester.pump(const Duration(seconds: 119));
      expect(upload.outcomes, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(upload.outcome, _failed(DriveUploadFailure.readyTimeout));
    });

    testWidgets('a page that stops taking chunks fails, nothing was sent', (
      tester,
    ) async {
      final upload = await start(tester);
      page().controller.answer = (_) => Completer<dynamic>().future;
      await say(tester, 'ready');
      await tester.pump(const Duration(seconds: 60));
      expect(upload.outcome, _failed(DriveUploadFailure.idleTimeout));
      expect(sendCount(), 0);
    });
  });

  group('cancel', () {
    testWidgets('while the file is looked up opens no page', (tester) async {
      final upload = _Upload(
        const HeadlessWebViewDriveUploader().start(_intent(), _file),
      );
      await upload.run.cancel();
      await tester.pump();
      expect(upload.outcome, _failed(DriveUploadFailure.cancelled));
      expect(platform.webViews, isEmpty);
    });

    testWidgets('before ready closes the page', (tester) async {
      final upload = await start(tester);
      await upload.run.cancel();
      expect(page().disposeCount, 1);
      expect(upload.outcome, _failed(DriveUploadFailure.cancelled));
    });

    testWidgets('completes once the page is closed', (tester) async {
      final disposing = Completer<void>();
      platform.onDispose = () => disposing.future;
      final upload = await start(tester);
      var cancelled = false;
      unawaited(upload.run.cancel().then((_) => cancelled = true));
      await tester.pump(const Duration(seconds: 4));
      expect(upload.outcome, _failed(DriveUploadFailure.cancelled));
      expect(cancelled, isFalse);

      disposing.complete();
      await tester.pump();
      expect(cancelled, isTrue);
    });

    testWidgets('never hangs on a WebView that does not start', (tester) async {
      final never = Completer<void>();
      platform.onRun = () => never.future;
      final upload = await start(tester);
      var cancelled = false;
      unawaited(upload.run.cancel().then((_) => cancelled = true));
      await tester.pump(const Duration(seconds: 5));
      expect(cancelled, isTrue);

      never.complete();
      await tester.pump();
      expect(page().disposeCount, 1);
    });

    testWidgets('between two chunks stops the transfer', (tester) async {
      files.contents[_path] = List.filled(3 * _mb, 7);
      final upload = await start(tester);
      final first = Completer<String>();
      page().controller.answer = (source) =>
          source.contains('atob') ? first.future : 'ok';
      await say(tester, 'ready');
      await upload.run.cancel();
      first.complete('ok');
      await tester.pump();

      expect(upload.outcome, _failed(DriveUploadFailure.cancelled));
      expect(page().sources.length, 2);
    });

    testWidgets('after the send is unknown', (tester) async {
      final upload = await startAndSend(tester);
      await upload.run.cancel();
      expect(upload.outcome, _unknown);
      expect(page().disposeCount, 1);
    });

    testWidgets('while the send is on its way is unknown', (tester) async {
      final upload = await start(tester);
      page().controller.answer = (source) =>
          _isSend(source) ? Completer<dynamic>().future : 'ok';
      await say(tester, 'ready');
      await upload.run.cancel();
      await tester.pump();
      expect(upload.outcome, _unknown);
    });

    testWidgets('twice, or after the outcome, changes nothing', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'done', _stored);
      await upload.run.cancel();
      await upload.run.cancel();
      expect(upload.outcome, isA<DriveUploadSaved>());
      expect(page().disposeCount, 1);
    });
  });

  group('answers of Drive', () {
    testWidgets('error 413 is a full Drive', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'error', {
        'error': {'message': 'no', 'status': 413},
      });
      expect(upload.outcome, _failed(DriveUploadFailure.driveFull));
    });

    for (final status in [400, 401, 403, 404, 409, 422, 429]) {
      testWidgets('error $status after the send is rejected', (tester) async {
        final upload = await startAndSend(tester);
        await say(tester, 'error', {
          'error': {'status': status},
        });
        expect(upload.outcome, _failed(DriveUploadFailure.rejected));
        expect(page().disposeCount, 1);
      });
    }

    for (final (name, extra) in <(String, Map<String, dynamic>)>[
      (
        'status 0',
        {
          'error': {'status': 0},
        },
      ),
      (
        'error 408',
        {
          'error': {'status': 408},
        },
      ),
      (
        'error 500',
        {
          'error': {'status': 500},
        },
      ),
      (
        'error 504',
        {
          'error': {'status': 504},
        },
      ),
      (
        'an error without status',
        {
          'error': {'message': 'Failed to fetch'},
        },
      ),
      ('an error without detail', {}),
    ]) {
      testWidgets('$name after the send is unknown', (tester) async {
        final upload = await startAndSend(tester);
        await say(tester, 'error', extra);
        expect(upload.outcome, _unknown);
        expect(sendCount(), 1);
        expect(page().disposeCount, 1);
      });
    }

    testWidgets('an error before the send is rejected', (tester) async {
      final upload = await start(tester);
      await say(tester, 'error');
      expect(upload.outcome, _failed(DriveUploadFailure.rejected));
    });

    testWidgets('a cancel before the send is rejected', (tester) async {
      final upload = await start(tester);
      await say(tester, 'cancel');
      expect(upload.outcome, _failed(DriveUploadFailure.rejected));
      expect(page().disposeCount, 1);
    });

    testWidgets('a cancel after the send is unknown', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'cancel');
      expect(upload.outcome, _unknown);
      expect(sendCount(), 1);
      expect(page().disposeCount, 1);
    });

    testWidgets('done without an id is unknown', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'done', {
        'document': [
          {'name': 'report.pdf'},
        ],
      });
      expect(upload.outcome, _unknown);
    });

    testWidgets('done before the send is dropped', (tester) async {
      final upload = await start(tester);
      await say(tester, 'done', _stored);
      expect(upload.outcomes, isEmpty);
      await upload.run.cancel();
    });

    testWidgets('a second ready never sends again', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'ready');
      expect(sendCount(), 1);
      await upload.run.cancel();
    });

    testWidgets('nothing after the outcome counts', (tester) async {
      final upload = await startAndSend(tester);
      await say(tester, 'done', _stored);
      await say(tester, 'done', _stored);
      await say(tester, 'error');
      await say(tester, 'result');
      page().killAndroidRenderer();
      page().failLoad();
      await tester.pump();
      expect(upload.outcome, isA<DriveUploadSaved>());
      expect(page().disposeCount, 1);
    });

    testWidgets('broken messages are dropped', (tester) async {
      final upload = await startAndSend(tester);
      for (final args in [
        <dynamic>[],
        <dynamic>[null, page().token],
        <dynamic>['{broken', page().token],
      ]) {
        unawaited(page().call(args));
        await tester.pump();
      }
      expect(upload.outcomes, isEmpty);
      await upload.run.cancel();
    });
  });

  group('the sender', () {
    const done = '{"type":"intent-intent-1:done","document":{"_id":"evil"}}';

    testWidgets('without the token of the main frame is dropped', (
      tester,
    ) async {
      final upload = await startAndSend(tester);
      for (final args in [
        <dynamic>[done],
        <dynamic>[done, ''],
        <dynamic>[done, 'guess'],
      ]) {
        unawaited(page().call(args));
        await tester.pump();
      }
      expect(upload.outcomes, isEmpty);
      await upload.run.cancel();
    });

    testWidgets('on another origin is dropped', (tester) async {
      final upload = await startAndSend(tester);
      for (final url in [
        'https://evil.example.com/intents',
        'http://drive.example.com/intents',
        'https://drive.example.com:8443/intents',
        'about:blank',
      ]) {
        page().controller.url = url;
        await say(tester, 'done', _stored);
      }
      expect(upload.outcomes, isEmpty);
      await upload.run.cancel();
    });

    testWidgets('two runs never share a token', (tester) async {
      final first = await start(tester);
      final second = await start(tester);
      expect(platform.webViews.map((w) => w.token).toSet(), hasLength(2));
      await first.run.cancel();
      await second.run.cancel();
    });
  });

  group('navigation', () {
    for (final url in [
      'https://evil.example.com/',
      'http://drive.example.com/intents',
      'about:blank',
      'data:text/html,hi',
    ]) {
      testWidgets('of the main frame to $url is cancelled and fails', (
        tester,
      ) async {
        final upload = await start(tester);
        expect(await page().navigate(url), NavigationActionPolicy.CANCEL);
        await tester.pump();
        expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
        expect(page().disposeCount, 1);
      });
    }

    testWidgets('off the origin after the send is unknown', (tester) async {
      final upload = await startAndSend(tester);
      expect(
        await page().navigate('https://evil.example.com/'),
        NavigationActionPolicy.CANCEL,
      );
      await tester.pump();
      expect(upload.outcome, _unknown);
    });

    testWidgets('on the origin or in a sub-frame goes on', (tester) async {
      final upload = await start(tester);
      expect(
        await page().navigate('https://drive.example.com/other'),
        NavigationActionPolicy.ALLOW,
      );
      expect(
        await page().navigate(
          'https://help.example.com/',
          isForMainFrame: false,
        ),
        NavigationActionPolicy.ALLOW,
      );
      await tester.pump();
      expect(upload.outcomes, isEmpty);
      await upload.run.cancel();
    });

    testWidgets('a page that moved away takes no byte and fails', (
      tester,
    ) async {
      final upload = await start(tester);
      page().controller.answer = (_) => 'lost';
      await say(tester, 'ready');
      expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
      expect(pushedBytes(), isEmpty);
    });

    testWidgets('a page reloaded before the send was sent nothing', (
      tester,
    ) async {
      final upload = await start(tester);
      page().controller.answer = (source) => _isSend(source) ? 'lost' : 'ok';
      await say(tester, 'ready');
      expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
    });

    testWidgets('a send without an answer is unknown', (tester) async {
      final upload = await start(tester);
      page().controller.answer = (source) => _isSend(source) ? null : 'ok';
      await say(tester, 'ready');
      expect(upload.outcome, _unknown);
    });
  });

  group('the intent', () {
    for (final (name, intent) in [
      ('http url', _intent(url: 'http://drive.example.com/intents')),
      ('data url', _intent(url: 'data:text/html,hi')),
      ('url without host', _intent(url: 'https:///intents')),
      ('no client', _intent(client: null)),
      ('wildcard client', _intent(client: '*')),
    ]) {
      testWidgets('with $name opens no page', (tester) async {
        final upload = await start(tester, intent: intent);
        expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
        expect(platform.webViews, isEmpty);
      });
    }
  });

  group('the page', () {
    testWidgets('failing to load fails before the send', (tester) async {
      for (final isForMainFrame in [true, null]) {
        platform.webViews.clear();
        final upload = await start(tester);
        page().failLoad(isForMainFrame: isForMainFrame);
        await tester.pump();
        expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
        expect(page().disposeCount, 1);
      }
    });

    testWidgets('failing to load after the send is unknown', (tester) async {
      final upload = await startAndSend(tester);
      page().failLoad(isForMainFrame: true);
      await tester.pump();
      expect(upload.outcome, _unknown);
    });

    testWidgets('answering an HTTP error fails', (tester) async {
      for (final status in [401, 429, 500]) {
        platform.webViews.clear();
        final upload = await start(tester);
        page().failHttp(status, isForMainFrame: true);
        await tester.pump();
        expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
      }
    });

    testWidgets('ignores sub-resource errors and cancelled loads', (
      tester,
    ) async {
      final upload = await start(tester);
      page().failLoad(isForMainFrame: false);
      page().failHttp(404, isForMainFrame: false);
      page().failLoad(type: WebResourceErrorType.CANCELLED);
      await tester.pump();
      expect(upload.outcomes, isEmpty);
      await upload.run.cancel();
    });

    testWidgets('whose renderer dies fails before the send', (tester) async {
      for (final kill in [
        (FakeWebView page) => page.killAndroidRenderer(),
        (FakeWebView page) => page.killIosRenderer(),
      ]) {
        platform.webViews.clear();
        final upload = await start(tester);
        kill(page());
        await tester.pump();
        expect(upload.outcome, _failed(DriveUploadFailure.rendererGone));
        expect(page().disposeCount, 1);
      }
    });

    testWidgets('whose renderer dies after the send is unknown', (
      tester,
    ) async {
      final upload = await startAndSend(tester);
      page().killIosRenderer();
      await tester.pump();
      expect(upload.outcome, _unknown);
    });

    testWidgets('that cannot start fails', (tester) async {
      platform.onRun = () async => throw StateError('no WebView');
      final upload = await start(tester);
      expect(upload.outcome, _failed(DriveUploadFailure.pageLoad));
    });

    testWidgets('gets the shim in the main frame at document start', (
      tester,
    ) async {
      final upload = await start(tester);
      final script = page().params.initialUserScripts!.single;
      expect(script.forMainFrameOnly, isTrue);
      expect(script.injectionTime, UserScriptInjectionTime.AT_DOCUMENT_START);
      expect(script.source, contains('window.self !== window.top'));
      expect(
        page().params.initialUrlRequest?.url.toString(),
        _intent().intentUrl.toString(),
      );
      final settings = page().params.initialSettings!;
      expect(settings.useShouldOverrideUrlLoading, isTrue);
      expect(settings.useOnRenderProcessGone, isTrue);
      await upload.run.cancel();
    });
  });
}

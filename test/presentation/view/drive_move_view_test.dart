import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_drive_picker/core.dart';
import 'package:twake_drive_picker/ui.dart';

import '../../test_utils/fake_web_view_platform.dart';

const _moved = {
  'document': [
    {'_id': 'file-1', 'name': 'a (1).pdf', 'path': '/Projects/a (1).pdf'},
  ],
};

final _failedOnly = allOf(
  isA<DriveMoveFailed>(),
  isNot(isA<DriveMoveUnknown>()),
);

void main() {
  late FakeWebViewPlatform platform;
  late List<DriveMoveOutcome> outcomes;
  late List<bool> busy;

  FakeWebView page() => platform.webView;
  final webView = find.byType(InAppWebView);
  final spinner = find.byType(CircularProgressIndicator);

  setUp(() {
    platform = FakeWebViewPlatform();
    InAppWebViewPlatform.instance = platform;
    outcomes = [];
    busy = [];
  });

  Future<void> show(
    WidgetTester tester, {
    String url = 'https://drive.example.com/intents?id=1',
    String? client = 'https://chat.example.com',
    Duration readyTimeout = const Duration(seconds: 120),
    ValueChanged<DriveMoveOutcome>? onOutcome,
    ValueChanged<bool>? onBusyChanged,
    List<String> fileIds = const ['file-"1"'],
  }) => tester.pumpWidget(
    MaterialApp(
      home: DriveMoveView(
        intent: WorkplaceIntent(
          intentId: 'intent-1',
          intentUrl: Uri.parse(url),
          client: client,
        ),
        fileIds: fileIds,
        confirmLabel: 'Move "here"',
        readyTimeout: readyTimeout,
        onOutcome: onOutcome ?? outcomes.add,
        onBusyChanged: onBusyChanged ?? busy.add,
      ),
    ),
  );

  Future<void> say(
    WidgetTester tester,
    String event, [
    Map<String, dynamic> extra = const {},
  ]) async {
    unawaited(page().say(event, extra: extra));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('sends the file once and shows a spinner until Drive is usable', (
    tester,
  ) async {
    await show(tester);
    expect(spinner, findsOneWidget);
    expect(page().sources, isEmpty);
    expect(
      page().params.initialUrlRequest?.url.toString(),
      'https://drive.example.com/intents?id=1',
    );

    await say(tester, 'ready');
    await say(tester, 'ready');
    expect(spinner, findsOneWidget);
    await say(tester, 'readyToUse');
    expect(spinner, findsNothing);
    expect(platform.webViews, hasLength(1));
    expect(platform.widgetCount, 1);
    final data = jsonEncode({
      'fileIds': ['file-"1"'],
      'confirmLabel': 'Move "here"',
    });
    expect(page().sources.single, contains('var data = $data;'));
    expect(
      page().sources.single,
      contains('location.origin !== "https://drive.example.com"'),
    );
    expect(
      page().sources.single,
      contains('origin: "https://chat.example.com"'),
    );
  });

  testWidgets('tells once when Drive starts and stops being busy', (
    tester,
  ) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'hideCross');
    await say(tester, 'hideCross');
    expect(busy, [true]);
    await say(tester, 'showCross');
    await say(tester, 'showCross');
    expect(busy, [true, false]);
    expect(outcomes, isEmpty);
  });

  for (final (name, end) in <(String, Future<void> Function(WidgetTester))>[
    ('an answer', (tester) => say(tester, 'done', _moved)),
    (
      'a lost page',
      (tester) async {
        page().killAndroidRenderer();
        await tester.pump();
      },
    ),
  ]) {
    testWidgets('is not busy any more after $name', (tester) async {
      await show(tester);
      await say(tester, 'ready');
      await say(tester, 'hideCross');
      await end(tester);
      expect(busy, [true, false]);
      expect(outcomes, hasLength(1));
      await say(tester, 'hideCross');
      expect(busy, [true, false]);
    });
  }

  testWidgets('an answer when Drive is not busy tells nothing about it', (
    tester,
  ) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'done', _moved);
    expect(busy, isEmpty);
    expect(outcomes, hasLength(1));
  });

  testWidgets('a host that throws when told still gets the outcome', (
    tester,
  ) async {
    await show(tester, onBusyChanged: (isBusy) => throw StateError('host'));
    await say(tester, 'ready');
    page().say('hideCross').ignore();
    await tester.pump();
    page().say('done', extra: _moved).ignore();
    await tester.pump();
    await tester.pump();
    expect(outcomes, hasLength(1));
  });

  testWidgets('disposed while busy tells nothing more', (tester) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'hideCross');
    await tester.pumpWidget(const SizedBox());
    expect(busy, [true]);
  });

  testWidgets('waits for the user without a limit once sent', (tester) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'readyToUse');
    await tester.pump(const Duration(hours: 1));
    expect(outcomes, isEmpty);
    expect(webView, findsOneWidget);
  });

  testWidgets('done gives the name and path, once, and closes the page', (
    tester,
  ) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'done', _moved);
    await say(tester, 'done', _moved);
    await say(tester, 'cancel');
    page().killAndroidRenderer();

    final moved = outcomes.single as DriveMoved;
    expect(moved.name, 'a (1).pdf');
    expect(moved.path, '/Projects/a (1).pdf');
    expect(moved.count, 1);
    expect(webView, findsNothing);
    expect(page().disposeCount, 1);
  });

  testWidgets('several files are sent at once, and done counts the files that '
      'Drive moved', (tester) async {
    await show(tester, fileIds: ['file-1', 'file-2', 'file-3']);
    await say(tester, 'ready');
    expect(
      page().sources.single,
      contains('"fileIds":["file-1","file-2","file-3"]'),
    );

    await say(tester, 'done', {
      'document': [
        {'_id': 'file-1', 'name': 'a.pdf', 'path': '/Projects/a.pdf'},
        {'_id': 'file-3', 'name': 'c.pdf', 'path': '/Projects/c.pdf'},
      ],
    });

    final moved = outcomes.single as DriveMoved;
    expect(moved.name, 'a.pdf');
    expect(moved.path, '/Projects/a.pdf');
    expect(moved.count, 2);
  });

  testWidgets('done without a file claims no move', (tester) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'done');
    expect(outcomes.single, isA<DriveMoveCancelled>());
  });

  testWidgets('done before the send is dropped', (tester) async {
    await show(tester);
    await say(tester, 'done', _moved);
    expect(outcomes, isEmpty);
  });

  testWidgets('cancel is a cancel, before or after the send', (tester) async {
    for (final ready in [false, true]) {
      outcomes.clear();
      await tester.pumpWidget(const SizedBox());
      platform.webViews.clear();
      await show(tester);
      if (ready) await say(tester, 'ready');
      await say(tester, 'cancel');
      expect(outcomes.single, isA<DriveMoveCancelled>());
      expect(webView, findsNothing);
    }
  });

  testWidgets('error fails', (tester) async {
    await show(tester);
    await say(tester, 'ready');
    await say(tester, 'error', {
      'error': {'status': 500},
    });
    expect(outcomes.single, isA<DriveMoveFailed>());
    expect(webView, findsNothing);
  });

  testWidgets('no ready within the limit fails', (tester) async {
    await show(tester);
    await tester.pump(const Duration(seconds: 119));
    expect(outcomes, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(outcomes.single, _failedOnly);
    await tester.pump();
    expect(webView, findsNothing);
  });

  test('the ready limit is 120 s by default', () {
    final view = DriveMoveView(
      intent: WorkplaceIntent(intentId: '1', intentUrl: Uri()),
      fileIds: const ['file-1'],
      confirmLabel: 'Move',
      onOutcome: outcomes.add,
    );
    expect(view.readyTimeout, const Duration(seconds: 120));
  });

  testWidgets('a page that refuses the data fails', (tester) async {
    await show(tester);
    page().controller.answer = (_) => 'lost';
    await say(tester, 'ready');
    expect(outcomes.single, _failedOnly);
  });

  testWidgets('a message from another origin is dropped', (tester) async {
    await show(tester);
    await say(tester, 'ready');
    page().controller.url = 'https://evil.example.com/';
    await say(tester, 'done', _moved);
    expect(outcomes, isEmpty);
  });

  testWidgets('the ready limit is the caller\'s', (tester) async {
    await show(tester, readyTimeout: const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    expect(outcomes.single, isA<DriveMoveFailed>());
  });

  for (final (name, fail) in <(String, FutureOr<void> Function(FakeWebView))>[
    ('a load failure', (page) => page.failLoad()),
    ('an HTTP error', (page) => page.failHttp(500, isForMainFrame: true)),
    ('a dead Android renderer', (page) => page.killAndroidRenderer()),
    ('a dead iOS renderer', (page) => page.killIosRenderer()),
    (
      'a navigation off the origin',
      (page) async => expect(
        await page.navigate('https://evil.example.com/'),
        NavigationActionPolicy.CANCEL,
      ),
    ),
  ]) {
    testWidgets('$name before the send fails and closes the page', (
      tester,
    ) async {
      await show(tester);
      await fail(page());
      await tester.pump();
      expect(outcomes.single, _failedOnly);
      expect(webView, findsNothing);
      expect(page().disposeCount, 1);
    });

    testWidgets('$name after the send is unknown and closes the page', (
      tester,
    ) async {
      await show(tester);
      await say(tester, 'ready');
      await fail(page());
      await tester.pump();
      expect(outcomes.single, isA<DriveMoveUnknown>());
      expect(webView, findsNothing);
      expect(page().disposeCount, 1);
    });
  }

  testWidgets('an unusable intent fails without a page', (tester) async {
    for (final (url, client) in [
      ('http://drive.example.com/', 'https://chat.example.com'),
      ('https://drive.example.com/', null),
    ]) {
      outcomes.clear();
      await tester.pumpWidget(const SizedBox());
      await show(tester, url: url, client: client);
      await tester.pump();
      expect(outcomes.single, _failedOnly);
      expect(platform.webViews, isEmpty);
    }
  });

  testWidgets('disposed before any outcome calls nothing', (tester) async {
    for (final ready in [false, true]) {
      platform.webViews.clear();
      await show(tester);
      if (ready) await say(tester, 'ready');
      await tester.pumpWidget(const SizedBox());
      expect(page().disposeCount, 1);
      await say(tester, 'ready');
      await say(tester, 'done', _moved);
      page().killIosRenderer();
      await tester.pump(const Duration(minutes: 5));
      expect(outcomes, isEmpty);
    }
  });

  testWidgets('the host can remove the view from onOutcome', (tester) async {
    var open = true;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => open
              ? DriveMoveView(
                  intent: WorkplaceIntent(
                    intentId: 'intent-1',
                    intentUrl: Uri.parse('https://drive.example.com/'),
                    client: 'https://chat.example.com',
                  ),
                  fileIds: const ['file-1'],
                  confirmLabel: 'Move',
                  onOutcome: (outcome) {
                    outcomes.add(outcome);
                    setState(() => open = false);
                  },
                )
              : const SizedBox(),
        ),
      ),
    );
    await say(tester, 'ready');
    await say(tester, 'done', _moved);
    expect(outcomes.single, isA<DriveMoved>());
    expect(find.byType(DriveMoveView), findsNothing);
    expect(page().disposeCount, 1);
  });

  testWidgets('a rebuild keeps the page and reports to the new callback', (
    tester,
  ) async {
    await show(tester);
    await say(tester, 'ready');
    final later = <DriveMoveOutcome>[];
    await show(tester, onOutcome: later.add);
    expect(platform.webViews, hasLength(1));
    await say(tester, 'done', _moved);
    expect(outcomes, isEmpty);
    expect(later.single, isA<DriveMoved>());
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class FakeWebViewPlatform extends InAppWebViewPlatform {
  final List<FakeWebView> webViews = [];
  int widgetCount = 0;
  Future<void> Function()? onRun;
  Future<void> Function()? onDispose;

  FakeWebView get webView => webViews.single;

  @override
  PlatformHeadlessInAppWebView createPlatformHeadlessInAppWebView(
    PlatformHeadlessInAppWebViewCreationParams params,
  ) {
    final webView = FakeWebView(params);
    webViews.add(webView);
    return _FakeHeadlessWebView(params, webView, this);
  }

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    widgetCount++;
    return _FakeWebViewWidget(params, this);
  }
}

class _FakeHeadlessWebView extends PlatformHeadlessInAppWebView {
  _FakeHeadlessWebView(super.params, this._webView, this._platform)
    : super.implementation();

  final FakeWebView _webView;
  final FakeWebViewPlatform _platform;
  bool _running = false;

  @override
  Future<void> run() async {
    await _platform.onRun?.call();
    _running = true;
    _webView.create();
  }

  @override
  Future<void> dispose() async {
    if (!_running) return;
    await _platform.onDispose?.call();
    _webView.disposeCount++;
  }
}

class FakeWebView {
  FakeWebView(this.params);

  final PlatformWebViewCreationParams<dynamic> params;
  late final FakeWebViewController controller = FakeWebViewController();
  late final dynamic _facade =
      params.controllerFromPlatform?.call(controller) ?? controller;
  int disposeCount = 0;

  List<String> get sources => controller.sources;

  String get shim => params.initialUserScripts!.single.source;

  String get token => RegExp(
    r'^\s+"([A-Za-z0-9+/=]+)"$',
    multiLine: true,
  ).firstMatch(shim)![1]!;

  void create() => params.onWebViewCreated?.call(_facade);

  Future<void> say(
    String event, {
    Map<String, dynamic> extra = const {},
    String intentId = 'intent-1',
  }) => post(jsonEncode({'type': 'intent-$intentId:$event', ...extra}));

  Future<void> post(String raw) => call([raw, token]);

  Future<void> call(List<dynamic> args) async =>
      controller.handlers.values.single(args);

  Future<NavigationActionPolicy?> navigate(
    String url, {
    bool isForMainFrame = true,
  }) async => await params.shouldOverrideUrlLoading?.call(
    _facade,
    NavigationAction(
      request: URLRequest(url: WebUri(url)),
      isForMainFrame: isForMainFrame,
    ),
  );

  void failLoad({bool? isForMainFrame, WebResourceErrorType? type}) =>
      params.onReceivedError?.call(
        _facade,
        _request(isForMainFrame),
        WebResourceError(
          type: type ?? WebResourceErrorType.HOST_LOOKUP,
          description: 'failed',
        ),
      );

  void failHttp(int status, {bool? isForMainFrame}) =>
      params.onReceivedHttpError?.call(
        _facade,
        _request(isForMainFrame),
        WebResourceResponse(statusCode: status),
      );

  void killAndroidRenderer() => params.onRenderProcessGone?.call(
    _facade,
    RenderProcessGoneDetail(didCrash: true),
  );

  void killIosRenderer() =>
      params.onWebContentProcessDidTerminate?.call(_facade);

  WebResourceRequest _request(bool? isForMainFrame) => WebResourceRequest(
    url: WebUri('https://drive.example.com/'),
    isForMainFrame: isForMainFrame,
  );
}

class FakeWebViewController extends PlatformInAppWebViewController {
  FakeWebViewController()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 'fake'),
      );

  final Map<String, JavaScriptHandlerCallback> handlers = {};
  final List<String> sources = [];
  String url = 'https://drive.example.com/intents?id=1';
  FutureOr<dynamic> Function(String source) answer = (_) => 'ok';

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) => handlers[handlerName] = callback;

  @override
  Future<WebUri?> getUrl() async => WebUri(url);

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    sources.add(source);
    return answer(source);
  }

  @override
  void dispose({bool isKeepAlive = false}) {}
}

class _FakeWebViewWidget extends PlatformInAppWebViewWidget {
  _FakeWebViewWidget(super.params, this._platform) : super.implementation();

  final FakeWebViewPlatform _platform;

  @override
  Widget build(BuildContext context) => _FakeWebViewBody(params, _platform);

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;

  @override
  void dispose() {}
}

class _FakeWebViewBody extends StatefulWidget {
  const _FakeWebViewBody(this.params, this.platform);

  final PlatformInAppWebViewWidgetCreationParams params;
  final FakeWebViewPlatform platform;

  @override
  State<_FakeWebViewBody> createState() => _FakeWebViewBodyState();
}

class _FakeWebViewBodyState extends State<_FakeWebViewBody> {
  late final FakeWebView _webView = FakeWebView(widget.params);

  @override
  void initState() {
    super.initState();
    widget.platform.webViews.add(_webView);
    _webView.create();
  }

  @override
  void dispose() {
    _webView.disposeCount++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

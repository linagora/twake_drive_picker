import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_drive_picker/core.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final String body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _response({
  String action = 'UPLOAD',
  String? href = 'https://drive.example.com/intents?id=1',
}) => jsonEncode({
  'data': {
    'id': 'intent-1',
    'attributes': {
      'action': action,
      'type': 'io.cozy.files',
      'permissions': ['GET'],
      'client': 'https://chat.example.com',
      'services': [
        if (href != null) {'slug': 'drive', 'href': href},
      ],
    },
  },
});

void main() {
  late _Adapter adapter;

  CreateDriveFileActionCall callOf(
    DriveFileAction action, {
    int status = 200,
    String? body,
  }) {
    adapter = _Adapter(status, body ?? _response());
    final config = WorkplaceConfig(
      dio: Dio()..httpClientAdapter = adapter,
      requireHttps: true,
    );
    return CreateDriveFileActionCall(
      CreateDriveIntentInteractor(
        WorkplaceRepositoryImpl(
          WorkplaceDataSourceImpl(config: config),
          WorkplaceDriveDataSourceImpl(
            executor: WorkplaceRequestExecutor(config: config),
          ),
        ),
      ),
      Uri.parse('https://platform.example.com'),
      action,
    );
  }

  for (final (action, value) in [
    (DriveFileAction.upload, 'UPLOAD'),
    (DriveFileAction.move, 'MOVE'),
  ]) {
    test('posts the $value intent of the contract', () async {
      final intent = await callOf(
        action,
        body: _response(action: value),
      ).call(const BearerTokenAccessMode('token'));

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.host, 'platform.example.com');
      expect(request.uri.path, '/intents');
      expect(request.headers['Authorization'], 'Bearer token');
      expect(jsonDecode(jsonEncode(request.data)), {
        'data': {
          'type': 'io.cozy.intents',
          'attributes': {
            'action': value,
            'type': 'io.cozy.files',
            'permissions': ['GET'],
            'data': <String, dynamic>{},
          },
        },
      });
      expect(intent.intentId, 'intent-1');
      expect(intent.client, 'https://chat.example.com');
      expect(intent.intentUrl.host, 'drive.example.com');
    });
  }

  test('rides the bridge as PICK does', () {
    expect(
      callOf(DriveFileAction.upload).bridgePolicy,
      BridgePolicy.bearerReplay,
    );
  });

  for (final status in [401, 413, 429, 500]) {
    test('lets the HTTP $status answer through, asked once', () async {
      await expectLater(
        callOf(
          DriveFileAction.upload,
          status: status,
        ).call(const BearerTokenAccessMode('token')),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            status,
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
    });
  }

  for (final (name, body, error) in [
    ('broken JSON', '{broken', isA<DioException>()),
    ('no service', _response(href: null), isA<StateError>()),
    (
      'an http service',
      _response(href: 'http://drive.example.com/'),
      isA<ArgumentError>(),
    ),
  ]) {
    test('fails on $name', () async {
      await expectLater(
        callOf(
          DriveFileAction.upload,
          body: body,
        ).call(const BearerTokenAccessMode('token')),
        throwsA(error),
      );
    });
  }
}

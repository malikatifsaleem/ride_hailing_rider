import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_hailing_rider/core/error/exceptions.dart';
import 'package:ride_hailing_rider/core/error/failures.dart';
import 'package:ride_hailing_rider/core/network/api_client.dart';
import 'package:ride_hailing_rider/core/network/interceptors/auth_interceptor.dart';
import 'package:ride_hailing_rider/core/network/interceptors/retry_interceptor.dart';
import 'package:ride_hailing_rider/core/network/retry_policy.dart';
import 'package:ride_hailing_rider/core/utils/result.dart';

class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this._script);

  final List<Future<ResponseBody> Function(RequestOptions options)> _script;
  final requests = <RequestOptions>[];

  final authHeaders = <Object?>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    requests.add(options);
    authHeaders.add(options.headers['Authorization']);
    if (_script.isEmpty) throw StateError('Unexpected request ${options.method} ${options.path}');
    return _script.removeAt(0)(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<ResponseBody> Function(RequestOptions) json(int status, Object body, {Map<String, String> headers = const {}}) =>
    (_) async => ResponseBody.fromString(jsonEncode(body), status, headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          for (final h in headers.entries) h.key: [h.value],
        });

Future<ResponseBody> Function(RequestOptions) connectionError() =>
    (options) async => throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
          error: const SocketException('Network is unreachable'),
        );

Future<ResponseBody> Function(RequestOptions) receiveTimeout() =>
    (options) async => throw DioException.receiveTimeout(timeout: const Duration(seconds: 10), requestOptions: options);

class FakeTokens implements AccessTokenProvider {
  String token = 'expired';
  int refreshCalls = 0;

  @override
  Future<String?> accessToken() async => token;

  @override
  Future<String?> refreshAccessToken() async {
    refreshCalls++;
    token = 'fresh';
    return token;
  }
}

({ApiClient client, ScriptedAdapter adapter, FakeTokens tokens}) build(
  List<Future<ResponseBody> Function(RequestOptions)> script,
) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
  final adapter = ScriptedAdapter(script);
  final tokens = FakeTokens();
  dio
    ..httpClientAdapter = adapter
    ..interceptors.addAll([
      AuthInterceptor(dio: dio, tokens: tokens),
      RetryInterceptor(dio: dio, policy: const RetryPolicy(maxRetries: 2), sleep: (_) async {}),
    ]);
  return (client: ApiClient(dio), adapter: adapter, tokens: tokens);
}

void main() {
  group('ApiClient error handling', () {
    test('maps structured server errors to ServerException with code and details', () async {
      final t = build([
        json(409, {
          'error': {'code': 'RIDE_ALREADY_COMPLETED', 'message': 'Already completed', 'details': {'status': 'completed'}},
        }),
      ]);

      final call = t.client.post('/api/rides/r1/cancel', idempotencyKey: 'key-123456');

      await expectLater(
        call,
        throwsA(isA<ServerException>()
            .having((e) => e.statusCode, 'status', 409)
            .having((e) => e.code, 'code', 'RIDE_ALREADY_COMPLETED')
            .having((e) => e.details['status'], 'details', 'completed')),
      );
    });

    test('maps failures to user-facing domain failures', () async {
      expect(mapExceptionToFailure(const ServerException(statusCode: 409, code: 'X', message: 'm')),
          isA<ConflictFailure>());
      expect(mapExceptionToFailure(const ServerException(statusCode: 404, code: 'X', message: 'm')),
          isA<NotFoundFailure>());
      expect(mapExceptionToFailure(const ServerException(statusCode: 422, code: 'X', message: 'm')),
          isA<ValidationFailure>());
      expect(mapExceptionToFailure(const ServerException(statusCode: 503, code: 'X', message: 'm')),
          isA<ServerFailure>());
      expect(mapExceptionToFailure(const NetworkException()), isA<NetworkFailure>());
      expect(mapExceptionToFailure(const RequestTimeoutException()), isA<TimeoutFailure>());
      expect(mapExceptionToFailure(const BadResponseException('x')), isA<UnexpectedResponseFailure>());
      expect(mapExceptionToFailure(TypeError()), isA<UnexpectedResponseFailure>());
    });

    test('retries transient 503s on idempotent requests and then succeeds', () async {
      final t = build([
        json(503, {'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'down'}}),
        json(200, {'id': 'r1'}),
      ]);

      final body = await t.client.get('/api/rides/r1');

      expect(body['id'], 'r1');
      expect(t.adapter.requests, hasLength(2));
    });

    test('retries a side-effect-free POST marked safe to retry', () async {
      final t = build([json(503, {}), json(200, {'estimateId': 'e1'})]);
      final body = await t.client.post('/api/rides/estimate', safeToRetry: true);
      expect(body['estimateId'], 'e1');
    });

    test('retries a POST only when it carries an Idempotency-Key', () async {
      final withoutKey = build([json(503, {}), json(200, {'ok': true})]);
      await expectLater(withoutKey.client.post('/api/rides/estimate'), throwsA(isA<ServerException>()));
      expect(withoutKey.adapter.requests, hasLength(1));

      final withKey = build([connectionError(), json(201, {'id': 'r1'})]);
      final body = await withKey.client.post('/api/rides', idempotencyKey: 'key-abcdefgh');
      expect(body['id'], 'r1');
      expect(withKey.adapter.requests, hasLength(2));
      expect(
        withKey.adapter.requests.map((r) => r.headers[ApiClient.idempotencyHeader]).toSet(),
        {'key-abcdefgh'},
        reason: 'every retry must reuse the same idempotency key',
      );
    });

    test('gives up after max retries and reports the device as offline', () async {
      final t = build([connectionError(), connectionError(), connectionError()]);

      await expectLater(t.client.get('/api/rides/r1'), throwsA(isA<NetworkException>()));
      expect(t.adapter.requests, hasLength(3)); // 1 + 2 retries
    });

    test('reports timeouts as RequestTimeoutException', () async {
      final t = build([receiveTimeout(), receiveTimeout(), receiveTimeout()]);
      await expectLater(t.client.get('/api/rides/r1'), throwsA(isA<RequestTimeoutException>()));
    });

    test('does not retry client errors', () async {
      final t = build([json(422, {'error': {'code': 'VALIDATION_ERROR', 'message': 'bad'}})]);
      await expectLater(t.client.get('/api/rides/r1'), throwsA(isA<ServerException>()));
      expect(t.adapter.requests, hasLength(1));
    });

    test('refreshes the token once on 401 and replays the request', () async {
      final t = build([
        json(401, {'error': {'code': 'UNAUTHORIZED', 'message': 'expired'}}),
        json(200, {'id': 'r1'}),
      ]);

      final body = await t.client.get('/api/rides/r1');

      expect(body['id'], 'r1');
      expect(t.tokens.refreshCalls, 1);
      expect(t.adapter.authHeaders, ['Bearer expired', 'Bearer fresh']);
    });

    test('a non-object JSON body is an unexpected response', () async {
      final t = build([json(200, ['not', 'an', 'object'])]);
      await expectLater(t.client.get('/api/rides/r1'), throwsA(isA<BadResponseException>()));
    });

    test('guardResult turns exceptions into typed failures', () async {
      final result = await guardResult<int>(() async => throw const NetworkException());
      expect(result.failureOrNull, isA<NetworkFailure>());
    });
  });

  group('RetryPolicy', () {
    const policy = RetryPolicy(baseDelay: Duration(milliseconds: 100), maxDelay: Duration(seconds: 1));

    test('backs off exponentially within the cap', () {
      for (var attempt = 0; attempt < 6; attempt++) {
        final delay = policy.delayFor(attempt);
        expect(delay, lessThanOrEqualTo(const Duration(seconds: 1)));
      }
      expect(policy.delayFor(0), lessThanOrEqualTo(const Duration(milliseconds: 100)));
    });

    test('honours Retry-After but never exceeds the cap', () {
      expect(policy.delayFor(0, retryAfter: const Duration(milliseconds: 300)), const Duration(milliseconds: 300));
      expect(policy.delayFor(0, retryAfter: const Duration(seconds: 30)), const Duration(seconds: 1));
    });
  });
}

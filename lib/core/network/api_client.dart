import 'package:dio/dio.dart';

import '../error/exceptions.dart';
import 'dio_error_mapper.dart';
import 'json_reader.dart';
import 'retry_policy.dart';

class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  static const idempotencyHeader = 'Idempotency-Key';

  Future<Json> get(
    String path, {
    Map<String, Object?>? query,
    CancelToken? cancelToken,
  }) =>
      _send(() => _dio.get<Object?>(
            path,
            queryParameters: query,
            cancelToken: cancelToken,
          ));

  Future<Json> post(
    String path, {
    Object? body,
    String? idempotencyKey,

    bool safeToRetry = false,
    Map<String, Object?>? headers,
    CancelToken? cancelToken,
  }) =>
      _send(() => _dio.post<Object?>(
            path,
            data: body,
            cancelToken: cancelToken,
            options: Options(extra: {RetryPolicy.safeToRetryKey: safeToRetry}, headers: {
              ...?headers,
              idempotencyHeader: ?idempotencyKey,
            }),
          ));

  Future<Json> _send(Future<Response<Object?>> Function() request) async {
    try {
      final response = await request();
      return asJsonObject(response.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } on FormatException catch (e) {
      throw BadResponseException('Malformed JSON: ${e.message}');
    }
  }
}

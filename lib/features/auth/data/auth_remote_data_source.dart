import '../../../core/network/api_client.dart';
import 'auth_dtos.dart';

class AuthRemoteDataSource {
  AuthRemoteDataSource(this._api);

  final ApiClient _api;

  Future<AuthTokensDto> login({required String phone}) async =>
      AuthTokensDto.fromJson(await _api.post('/api/auth/login', body: {'phone': phone}));

  Future<AuthTokensDto> refresh(String refreshToken) async => AuthTokensDto.fromJson(
        await _api.post('/api/auth/refresh', body: {'refreshToken': refreshToken}),
      );
}

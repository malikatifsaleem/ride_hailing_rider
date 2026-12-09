import '../../../core/network/json_reader.dart';

class AuthTokensDto {
  const AuthTokensDto({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.userId,
    required this.userName,
  });

  factory AuthTokensDto.fromJson(Json json) {
    final user = json.requireObject('user');
    return AuthTokensDto(
      accessToken: json.requireString('accessToken'),
      refreshToken: json.requireString('refreshToken'),
      expiresIn: Duration(seconds: json.requireInt('expiresIn')),
      userId: user.requireString('id'),
      userName: user.requireString('name'),
    );
  }

  final String accessToken;
  final String refreshToken;
  final Duration expiresIn;
  final String userId;
  final String userName;
}

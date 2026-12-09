import 'package:equatable/equatable.dart';

import '../../../core/utils/result.dart';

class AuthUser extends Equatable {
  const AuthUser({required this.id, required this.name});

  final String id;
  final String name;

  @override
  List<Object?> get props => [id, name];
}

abstract interface class AuthRepository {
  Future<Result<AuthUser>> ensureSignedIn();

  Future<void> signOut();
}

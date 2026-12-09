import 'package:equatable/equatable.dart';

import '../../../../core/geo/geo_point.dart';

class Place extends Equatable {
  const Place({
    required this.id,
    required this.name,
    required this.address,
    required this.location,
  });

  final String id;
  final String name;
  final String address;
  final GeoPoint location;

  String get label => name;

  @override
  List<Object?> get props => [id, name, address, location];
}

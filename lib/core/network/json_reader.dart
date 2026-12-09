import '../error/exceptions.dart';

typedef Json = Map<String, dynamic>;

extension JsonReader on Json {
  T _require<T>(String key) {
    final value = this[key];
    if (value is T) return value;
    throw BadResponseException(
      'Field "$key" expected ${T.toString()} but was ${value.runtimeType}',
    );
  }

  T? _optional<T>(String key) {
    final value = this[key];
    if (value == null || value is T) return value as T?;
    throw BadResponseException(
      'Field "$key" expected ${T.toString()}? but was ${value.runtimeType}',
    );
  }

  String requireString(String key) => _require<String>(key);
  String? optionalString(String key) => _optional<String>(key);

  int requireInt(String key) => _require<num>(key).toInt();
  int? optionalInt(String key) => _optional<num>(key)?.toInt();

  double requireDouble(String key) => _require<num>(key).toDouble();
  double? optionalDouble(String key) => _optional<num>(key)?.toDouble();

  bool requireBool(String key) => _require<bool>(key);

  Json requireObject(String key) => _asJson(_require<Map>(key), key);
  Json? optionalObject(String key) {
    final map = _optional<Map>(key);
    return map == null ? null : _asJson(map, key);
  }

  List<Json> requireObjectList(String key) {
    final list = _require<List>(key);
    return [
      for (final item in list)
        if (item is Map)
          _asJson(item, key)
        else
          throw BadResponseException('Field "$key" contains a non-object item'),
    ];
  }

  DateTime requireDateTime(String key) {
    final parsed = DateTime.tryParse(requireString(key));
    if (parsed == null) throw BadResponseException('Field "$key" is not a valid date');
    return parsed;
  }

  DateTime? optionalDateTime(String key) {
    final raw = optionalString(key);
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) throw BadResponseException('Field "$key" is not a valid date');
    return parsed;
  }

  static Json _asJson(Map map, String key) {
    try {
      return map.cast<String, dynamic>();
    } catch (_) {
      throw BadResponseException('Field "$key" is not a JSON object');
    }
  }
}

Json asJsonObject(Object? body) {
  if (body is Map) return body.cast<String, dynamic>();
  throw BadResponseException('Expected a JSON object but got ${body.runtimeType}');
}

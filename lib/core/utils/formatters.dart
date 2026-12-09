import 'package:intl/intl.dart';

abstract final class Formatters {
  static String duration(Duration d) {
    final minutes = (d.inSeconds / 60).ceil();
    if (minutes < 1) return '1 min';
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  static String distance(int meters) {
    if (meters < 1000) return '$meters m';
    return '${(meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0)} km';
  }

  static String arrivalTime(Duration fromNow, {DateTime? now}) =>
      DateFormat.Hm().format((now ?? DateTime.now()).add(fromNow));

  static String rating(double rating) => rating.toStringAsFixed(1);
}

import 'package:flexyear/utils/app_strings.dart';

/// One step whose time was changed by the timeclock exception.
class TimeclockChange {
  const TimeclockChange({
    required this.label,
    required this.original,
    required this.updated,
  });

  final String label; // "Check In", "Lunch In", ...
  final String? original; // "07:46:58" (null when there was no entry)
  final String? updated; // "07:00:00" (null when there is no entry)
}

/// One modified attendance day from GET attendance/timeclock-exception.
///
/// Response item:
/// {
///   "id": 219183,
///   "client_name": "Corporate Advocate Client",
///   "date": "2026-11-24",
///   "details": {
///     "original":   { "check_in": "2026-11-24 07:46:58", "lunch_in": "...", "lunch_out": "", "check_out": "" },
///     "attributes": { "check_in": "2026-11-24 07:00:00", "lunch_in": "...", "lunch_out": "", "check_out": "2026-11-24 17:00:00" }
///   }
/// }
class TimeclockException {
  const TimeclockException({
    required this.id,
    required this.clientName,
    required this.date,
    required this.changes,
    required this.totalHours,
  });

  /// Used in attendance/{id}/approved and attendance/{id}/rejected.
  final int id;
  final String clientName;
  final DateTime? date;
  final List<TimeclockChange> changes;
  final String totalHours;

  /// API key -> translation key for the label, in display order.
  static const _steps = {
    'check_in': 'tc_check_in',
    'lunch_in': 'tc_lunch_in',
    'lunch_out': 'tc_lunch_out',
    'check_out': 'tc_check_out',
  };

  factory TimeclockException.fromJson(Map json) {
    final details = json['details'] is Map ? json['details'] as Map : const {};
    final original = details['original'] is Map ? details['original'] as Map : const {};
    final updated = details['attributes'] is Map ? details['attributes'] as Map : const {};

    final changes = <TimeclockChange>[];
    _steps.forEach((key, labelKey) {
      final before = _clean(original[key]);
      final after = _clean(updated[key]);

      // Only list steps that actually changed
      if ((before != null || after != null) && before != after) {
        changes.add(TimeclockChange(
          label: AppStrings.tr(labelKey),
          original: _timeOnly(before),
          updated: _timeOnly(after),
        ));
      }
    });

    // Not in the response yet; shown as "-" until the API sends it.
    final hours = _clean(json['total_worked_hour']) ??
        _clean(updated['total_worked_hour']);

    return TimeclockException(
      id: int.tryParse('${json['id'] ?? ''}') ?? 0,
      clientName: _clean(json['client_name']) ?? '',
      date: DateTime.tryParse(_clean(json['date']) ?? ''),
      changes: changes,
      totalHours: hours ?? '-',
    );
  }

  /// null for null / "" / "null", otherwise the trimmed text.
  static String? _clean(dynamic value) {
    if (value == null) return null;
    final s = '$value'.trim();
    return s.isEmpty || s == 'null' ? null : s;
  }

  /// "2026-11-24 07:46:58" -> "07:46:58"
  static String? _timeOnly(String? value) {
    if (value == null) return null;
    final m = RegExp(r'(\d{1,2}:\d{2}(?::\d{2})?)').firstMatch(value);
    return m?.group(1) ?? value;
  }

  /// "Tuesday, 24 November 2026" / "martes, 24 de noviembre de 2026"
  String get dateLabel {
    final d = date;
    return d == null ? AppStrings.tr('attendance') : AppStrings.longDate(d);
  }
}
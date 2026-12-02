/// Calendar coordinates in Cambodia, independent of the device's timezone.
/// The returned UTC DateTime is for calendar grouping/formatting only; persist
/// the original instant when sending transactions to the API.
const _cambodiaOffset = Duration(hours: 7);

DateTime reportingDate(DateTime instant) =>
    instant.toUtc().add(_cambodiaOffset);

/// Converts calendar coordinates from a date picker to midnight in Cambodia.
DateTime reportingMidnight(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).subtract(_cambodiaOffset);

String reportingMonth(DateTime instant) {
  final date = reportingDate(instant);
  return '${date.year}-${date.month.toString().padLeft(2, '0')}';
}

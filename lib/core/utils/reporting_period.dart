/// Calendar coordinates in Cambodia, independent of the device's timezone.
/// The returned UTC DateTime is for calendar grouping/formatting only; persist
/// the original instant when sending transactions to the API.
DateTime reportingDate(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 7));

String reportingMonth(DateTime instant) {
  final date = reportingDate(instant);
  return '${date.year}-${date.month.toString().padLeft(2, '0')}';
}

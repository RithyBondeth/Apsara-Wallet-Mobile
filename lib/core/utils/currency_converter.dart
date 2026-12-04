import 'package:apsara_wallet_mobile/core/enums/currency_enum.dart';

/// Converts between the currencies the app accepts and its storage unit (KHR).
///
/// Every transaction is persisted in whole riel (`amountKhr`), so a USD entry
/// is booked at the same best-known rate used by the UI (live, last-good cache,
/// then 4,100 fallback). KHR remains authoritative; USD display is its current
/// equivalent, rather than a historical original-dollar amount.
class CurrencyConverter {
  CurrencyConverter._();

  /// Last-resort rate when the app has neither a live nor a cached rate.
  static const int khrPerUsd = 4100;

  /// Converts a US-dollar amount to whole riel.
  static int usdToKhr(double usd, {double rate = 4100}) =>
      (usd * _validRate(rate)).round();

  /// Converts whole riel to US dollars.
  static double khrToUsd(int khr, {double rate = 4100}) =>
      khr / _validRate(rate);

  /// Normalises an amount entered in [currency] into the stored riel unit.
  /// KHR is taken as-is (rounded); USD is converted via [usdToKhr].
  static int toKhr(
    double amount,
    ECurrencyType currency, {
    double khrPerUsd = 4100,
  }) => currency == ECurrencyType.usd
      ? usdToKhr(amount, rate: khrPerUsd)
      : amount.round();

  static double _validRate(double rate) {
    if (!rate.isFinite || rate <= 0) throw ArgumentError.value(rate, 'rate');
    return rate;
  }
}

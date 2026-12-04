import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final _khmerDigits = RegExp(r'[០-៩]');

String _normalizeKhmerDigits(String text) => text.replaceAllMapped(
  _khmerDigits,
  (match) {
    const khmerZero = 0x17E0;
    const asciiZero = 0x30;
    return String.fromCharCode(match[0]!.codeUnitAt(0) - khmerZero + asciiZero);
  },
);

/// Normalizes Khmer digits in fields that apply their own amount formatting.
class KhmerAmountFormatter extends TextInputFormatter {
  const KhmerAmountFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: _normalizeKhmerDigits(newValue.text));
}

/// Groups the integer part with commas and accepts Khmer and ASCII digits.
/// USD accepts two decimal places. KHR accepts whole amounts.
class GroupedAmountFormatter extends TextInputFormatter {
  const GroupedAmountFormatter({required this.decimal});

  final bool decimal;

  static final _group = NumberFormat.decimalPattern('en_US');
  static final _withCents = RegExp(r'^\d{0,12}(\.\d{0,2})?$');
  static final _wholeAmount = RegExp(r'^\d{1,12}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = _normalizeKhmerDigits(newValue.text).replaceAll(',', '');
    if (raw.isEmpty) return const TextEditingValue();

    final pattern = decimal ? _withCents : _wholeAmount;
    if (!pattern.hasMatch(raw)) return oldValue;

    final dot = raw.indexOf('.');
    final intPart = dot < 0 ? raw : raw.substring(0, dot);
    final rest = dot < 0 ? '' : raw.substring(dot);
    final grouped = intPart.isEmpty ? '' : _group.format(int.parse(intPart));
    final text = '$grouped$rest';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

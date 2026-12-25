import 'package:intl/intl.dart';

/// Numbers follow the reader's language: Turkish and Arabic write a decimal
/// comma, English writes a point. One place, so a price cannot be formatted two
/// ways in the same app.
String _localeOf(String lang) => lang == 'en' ? 'en' : 'tr';

/// An amount with [decimals] places, always showing them: 149.9 renders as
/// "149,90" in tr and ar, "149.90" in en.
String formatDecimal(String lang, num value, {int decimals = 2}) =>
    NumberFormat.decimalPatternDigits(
      locale: _localeOf(lang),
      decimalDigits: decimals,
    ).format(value);

/// Latin digits (0-9) in every language (owner rule).
///
/// MaterialLocalizations.formatTimeOfDay formats with the Material locale, and
/// Material's Arabic localization writes 7:30 as ٧:٣٠. Nothing of ours sees
/// that string before it reaches the screen - there is no wrapper to put in the
/// way - so the call site has to put the digits back.
String latinDigits(String text) => text.replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06F0-\u06F9]'),
      (m) {
        final c = m[0]!.codeUnitAt(0);
        final d = c >= 0x6F0 ? c - 0x6F0 : c - 0x660;
        return String.fromCharCode(d + 0x30);
      },
    );

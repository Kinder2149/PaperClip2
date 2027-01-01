import 'package:intl/intl.dart';

class GameFormat {
  static const String _locale = 'fr_FR';

  static final NumberFormat _money2 = NumberFormat.currency(
    locale: _locale,
    symbol: '€',
    decimalDigits: 2,
  );

  static final NumberFormat _money1 = NumberFormat.currency(
    locale: _locale,
    symbol: '€',
    decimalDigits: 1,
  );

  static final NumberFormat _decimal1 = NumberFormat.decimalPattern(_locale)
    ..minimumFractionDigits = 1
    ..maximumFractionDigits = 1;

  static final NumberFormat _decimal0 = NumberFormat.decimalPattern(_locale)
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = 0;

  static final NumberFormat _upToOneDecimal = NumberFormat('#,##0.#', _locale);

  static final NumberFormat _metalPerClip = NumberFormat('0.00#', _locale);

  static final NumberFormat _int = NumberFormat.decimalPattern(_locale);

  static String money(double value, {int decimals = 2}) {
    if (decimals == 2) return _money2.format(value);
    if (decimals == 1) return _money1.format(value);

    final fmt = NumberFormat.currency(
      locale: _locale,
      symbol: '€',
      decimalDigits: decimals,
    );
    return fmt.format(value);
  }

  static String intWithSeparators(int value) {
    return _int.format(value);
  }

  static String number(double value, {int decimals = 1}) {
    if (decimals == 1) return _decimal1.format(value);
    if (decimals == 0) return _decimal0.format(value);

    final fmt = NumberFormat.decimalPattern(_locale)
      ..minimumFractionDigits = decimals
      ..maximumFractionDigits = decimals;
    return fmt.format(value);
  }

  /// Une décimale au plus : « 24 », « 14,4 ».
  static String upToOneDecimal(double value) => _upToOneDecimal.format(value);

  /// Métal par trombone : « 0,10 », « 0,095 ».
  static String metalPerClip(double value) => _metalPerClip.format(value);

  /// « 3 h 05 », « 12 min », « moins d'une minute ».
  static String duration(Duration value) {
    final minutes = value.inMinutes;
    if (minutes >= 60) return '${intWithSeparators(value.inHours)} h ${'${minutes % 60}'.padLeft(2, '0')}';
    return minutes == 0 ? 'moins d\'une minute' : '$minutes min';
  }

  /// Temps restant, à la seconde : « 2 min 40 », « 3 min », « 45 s ».
  static String countdown(Duration value) {
    final seconds = (value.inMilliseconds / 1000).ceil();
    if (seconds < 60) return '$seconds s';
    final rest = seconds % 60;
    return '${seconds ~/ 60} min${rest == 0 ? '' : ' ${'$rest'.padLeft(2, '0')}'}';
  }

  static String date(DateTime value) => DateFormat('dd/MM/yyyy').format(value.toLocal());

  static String dateTime(DateTime value) => DateFormat("dd/MM/yyyy 'à' HH:mm").format(value.toLocal());
}

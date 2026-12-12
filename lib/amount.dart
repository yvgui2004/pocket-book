/// 单笔记账和预算共用的金额边界：有限、正数、最高一百万元、精确到分。
const maxLedgerAmount = 1000000.0;

final _decimalPattern = RegExp(
  r'^([+-]?)(?:(\d+)(?:\.(\d*))?|\.(\d+))(?:[eE]([+-]?\d+))?$',
);
final _ten = BigInt.from(10);
final _maxWhole = BigInt.from(1000000);
final _maxCents = BigInt.from(100000000);

/// 把外部金额归一到分；不合法或归一后为零时返回 null。
double? normalizeAmount(num? raw) {
  if (raw == null || (raw is double && !raw.isFinite)) return null;
  // double.toString 给出能代表该值的十进制文本，后续不再做二进制乘法或补偿。
  return parseAmount(raw.toString());
}

/// 文本入口直接做十进制解析，避免先转 double 后丢失超上限或半分边界信息。
double? parseAmount(String raw) {
  final text = raw.trim();
  // 限制异常输入的计算量；正常账目和科学计数法远小于这个长度。
  if (text.isEmpty || text.length > 1000) return null;
  final match = _decimalPattern.firstMatch(text);
  if (match == null || match.group(1) == '-') return null;

  final whole = match.group(2) ?? '';
  final fraction = match.group(3) ?? match.group(4) ?? '';
  final exponent = int.tryParse(match.group(5) ?? '0');
  if (exponent == null || exponent.abs() > 10000) return null;

  final digits = '$whole$fraction';
  final unscaled = BigInt.tryParse(digits);
  if (unscaled == null || unscaled == BigInt.zero) return null;
  final scale = fraction.length - exponent;

  // 先用原始十进制值检查上限，不能用舍入后的值代替这次检查。
  if (scale <= 0) {
    if (unscaled * _ten.pow(-scale) > _maxWhole) return null;
  } else {
    if (unscaled > _maxWhole * _ten.pow(scale)) return null;
  }

  final BigInt cents;
  if (scale <= 0) {
    cents = unscaled * BigInt.from(100) * _ten.pow(-scale);
  } else {
    final numerator = unscaled * BigInt.from(100);
    final denominator = _ten.pow(scale);
    var quotient = numerator ~/ denominator;
    final remainder = numerator.remainder(denominator);
    if (remainder * BigInt.from(2) >= denominator) quotient += BigInt.one;
    cents = quotient;
  }
  if (cents < BigInt.one || cents > _maxCents) return null;
  return cents.toInt() / 100;
}

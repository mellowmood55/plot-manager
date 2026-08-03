/// Tolerant parser for Safaricom M-Pesa confirmation SMS messages.
///
/// Returns [MpesaParseResult] with any fields it could confidently extract.
/// It never throws: on no-match the relevant field is simply null, so callers
/// can always fall back to manual entry.
class MpesaParseResult {
  const MpesaParseResult({this.receipt, this.amountKes});

  final String? receipt;
  final double? amountKes;

  bool get hasAny => receipt != null || amountKes != null;
}

class MpesaParser {
  const MpesaParser._();

  // Receipt code: 10-char alphanumeric block that precedes "Confirmed".
  // Example: "SI73ABCD12 Confirmed. ..."
  static final RegExp _receiptRegex = RegExp(
    r'\b([A-Z0-9]{10})\b(?=\s+Confirmed)',
    caseSensitive: false,
  );

  // Fallback: first 10-char alphanumeric token containing at least one digit.
  static final RegExp _receiptFallbackRegex = RegExp(
    r'\b([A-Z]{2}[A-Z0-9]{8})\b',
    caseSensitive: false,
  );

  // Amount: "Ksh1,500.00", "KES 1,500", "Kshs. 2000".
  static final RegExp _amountRegex = RegExp(
    r'(?:ksh(?:s)?|kes)\.?\s*([\d,]+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static MpesaParseResult parse(String message) {
    if (message.trim().isEmpty) return const MpesaParseResult();

    String? receipt;
    final receiptMatch = _receiptRegex.firstMatch(message);
    if (receiptMatch != null) {
      receipt = receiptMatch.group(1)?.toUpperCase();
    } else {
      final fallback = _receiptFallbackRegex.firstMatch(message);
      final candidate = fallback?.group(1);
      if (candidate != null && RegExp(r'\d').hasMatch(candidate)) {
        receipt = candidate.toUpperCase();
      }
    }

    double? amount;
    final amountMatch = _amountRegex.firstMatch(message);
    if (amountMatch != null) {
      final raw = amountMatch.group(1)?.replaceAll(',', '');
      if (raw != null) {
        amount = double.tryParse(raw);
      }
    }

    return MpesaParseResult(receipt: receipt, amountKes: amount);
  }
}

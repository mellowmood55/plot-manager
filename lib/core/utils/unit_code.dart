/// Unit ID helpers: LETTER-### format (floor 0 → A, floor 1 → B, …).
class UnitCode {
  UnitCode._();

  static const defaultFormat = 'LETTER-###';

  static String letterForFloor(int floor) {
    final f = floor < 0 ? 0 : floor;
    return String.fromCharCode(65 + (f % 26));
  }

  static String format(String letter, int sequence) {
    final seq = sequence.clamp(1, 999);
    return '${letter.toUpperCase()}-${seq.toString().padLeft(3, '0')}';
  }

  /// Accepts A1, a-1, a001, A-1, etc. Forces letter from [floor].
  static String normalize(String raw, {required int floor}) {
    final letter = letterForFloor(floor);
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final seq = int.tryParse(digits) ?? 1;
    return format(letter, seq);
  }

  static int? sequenceOf(String code) {
    final digits = code.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits);
  }

  static String? letterOf(String code) {
    final m = RegExp(r'^[A-Za-z]').firstMatch(code.trim());
    return m?.group(0)?.toUpperCase();
  }

  /// Next free sequence on [floor], or null if floor is full.
  static String? suggestNext({
    required List<String> existingCodes,
    required int floor,
    required int capacity,
  }) {
    if (capacity <= 0) return null;
    final letter = letterForFloor(floor);
    final used = <int>{};
    for (final code in existingCodes) {
      if (letterOf(code) != letter) continue;
      final s = sequenceOf(code);
      if (s != null) used.add(s);
    }
    for (var i = 1; i <= capacity; i++) {
      if (!used.contains(i)) return format(letter, i);
    }
    return null;
  }

  static int usedOnFloor(List<String> existingCodes, int floor) {
    final letter = letterForFloor(floor);
    return existingCodes.where((c) => letterOf(c) == letter).length;
  }

  static Map<String, int> defaultUnitsPerFloor({
    required int floorsCount,
    int perFloor = 4,
  }) {
    final map = <String, int>{};
    for (var f = 0; f <= floorsCount; f++) {
      map['$f'] = perFloor;
    }
    return map;
  }

  static Map<String, int> parseUnitsPerFloor(dynamic raw) {
    if (raw is Map) {
      return raw.map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );
    }
    return {};
  }
}

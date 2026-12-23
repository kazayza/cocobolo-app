/// تطبيع البحث العربي الموحّد — مرآة StringExtensions.cs في
/// بلازور وshared/arabic-search.js في الـAPI: أ/إ/آ ← ا،
/// ة ← ه، ى ← ي، ئ/ؤ ← ء، حذف التشكيل والتطويل، والأرقام
/// العربية (٠١٢ و۰۱۲) ← إنجليزية في صيغة البحث.
library;

String normalizeArabic(String? input) {
  if (input == null) return '';
  return input
      .replaceAll(RegExp(r'[ـً-ٰٟ]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[ئؤ]'), 'ء');
}

String normalizeForSearch(String? input) {
  final normalized = normalizeArabic(input).toLowerCase();
  final buffer = StringBuffer();
  for (final rune in normalized.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + (rune - 0x0660));
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + (rune - 0x06F0));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

String phoneDigits(String? input) {
  if (input == null) return '';
  return normalizeForSearch(input).replaceAll(RegExp(r'[^0-9]'), '');
}

/// ContainsArabic في بلازور: مطابقة مطبّعة، أو مطابقة أرقام
/// الهاتف/الرقم القومي بأي صيغة حين لا حروف في نص البحث.
bool containsArabic(String? source, String? searchTerm) {
  if (source == null || searchTerm == null) return false;
  if (source.isEmpty || searchTerm.isEmpty) return false;
  final needle = normalizeForSearch(searchTerm).trim();
  if (needle.isEmpty) return false;
  if (normalizeForSearch(source).contains(needle)) return true;
  final digits = phoneDigits(searchTerm);
  final hasLetter = RegExp(r'\p{L}', unicode: true).hasMatch(searchTerm);
  return digits.length >= 3 &&
      !hasLetter &&
      phoneDigits(source).contains(digits);
}

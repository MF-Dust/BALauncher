int versionCompare(String v1, String v2) {
  final left = v1.split('.');
  final right = v2.split('.');
  final len = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < len; i++) {
    final a = int.tryParse(i < left.length ? left[i] : '0') ?? 0;
    final b = int.tryParse(i < right.length ? right[i] : '0') ?? 0;
    if (a > b) return 1;
    if (a < b) return -1;
  }
  return 0;
}

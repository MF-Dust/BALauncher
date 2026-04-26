String bytesToSize(num bytes, {int fractionDigits = 2}) {
  if (bytes <= 0) return '0KB';
  const sizes = ['B', 'KB', 'MB', 'GB', 'TB'];
  var i = 0;
  var value = bytes.toDouble();
  while (value >= 1024 && i < sizes.length - 1) {
    value /= 1024;
    i++;
  }
  final formatted = value.toStringAsFixed(fractionDigits);
  return '${formatted.replaceFirst(RegExp(r'\.?0+$'), '')}${sizes[i]}';
}

String secondsToReadable(num seconds) {
  var value = seconds.isFinite ? seconds.floor() : 0;
  if (value < 0) value = 0;
  final hours = value ~/ 3600;
  value %= 3600;
  final minutes = value ~/ 60;
  final secs = value % 60;
  if (hours > 0) {
    return '${hours}h ${minutes}m ${secs}s';
  }
  if (minutes > 0) {
    return '${minutes}m ${secs}s';
  }
  return '${secs}s';
}

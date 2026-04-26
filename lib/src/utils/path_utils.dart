import 'dart:io';

import 'package:path/path.dart' as p;

import '../constants.dart';

String ensureGameInstallPath(String value) {
  var result = value;
  final normalized = p.normalize(value).replaceAll('/', r'\');
  final lower = normalized.toLowerCase();
  final suffix = p.join(yostarRootName, gameDirectoryName).toLowerCase();
  final rootSuffix = yostarRootName.toLowerCase();
  if (lower.endsWith(suffix)) return result;
  if (lower.endsWith(rootSuffix)) return p.join(result, gameDirectoryName);
  return p.join(result, yostarRootName, gameDirectoryName);
}

String? nearestExistingDirectory(String value) {
  var current = Directory(value);
  while (true) {
    if (current.existsSync()) return current.path;
    final parent = current.parent;
    if (parent.path == current.path) return null;
    current = parent;
  }
}

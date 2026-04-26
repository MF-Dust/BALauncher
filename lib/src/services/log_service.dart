import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LogService {
  LogService._(this._file);

  final File _file;

  static Future<LogService> create() async {
    final supportDir = await getApplicationSupportDirectory();
    final logDir = Directory(p.join(supportDir.path, 'logs'));
    await logDir.create(recursive: true);
    final file = File(p.join(logDir.path, 'running.log'));
    return LogService._(file);
  }

  Future<void> info(String prefix, Object? message) =>
      _write('INFO', prefix, message);

  Future<void> warn(String prefix, Object? message) =>
      _write('WARN', prefix, message);

  Future<void> error(String prefix, Object? message, [StackTrace? stackTrace]) {
    final text = stackTrace == null ? '$message' : '$message\n$stackTrace';
    return _write('ERROR', prefix, text);
  }

  Future<void> _write(String level, String prefix, Object? message) async {
    try {
      final now = DateTime.now().toIso8601String();
      await _file.writeAsString(
        '[$now][$level][$prefix] $message\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Logging must never break launcher control flow.
    }
  }
}

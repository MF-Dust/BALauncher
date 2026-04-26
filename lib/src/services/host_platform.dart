import 'dart:io';

class HostPlatform {
  const HostPlatform();

  bool get isWindows => Platform.isWindows;
  bool get isLinux => Platform.isLinux;
  String get resolvedExecutable => Platform.resolvedExecutable;
  Map<String, String> get environment => Platform.environment;

  String get homeDirectory {
    if (isWindows) return environment['USERPROFILE'] ?? '';
    return environment['HOME'] ?? '';
  }
}

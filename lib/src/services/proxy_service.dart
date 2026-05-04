import 'dart:async';
import 'dart:io';

import '../models/launcher_models.dart';

class ProxyService {
  ProxyMode _mode = ProxyMode.direct;
  ProxyInfo _proxyInfo = const ProxyInfo();
  Timer? _timer;

  ProxyInfo get proxyInfo => _proxyInfo;
  ProxyMode get mode => _mode;

  Future<void> setMode(ProxyMode mode) async {
    _mode = mode;
    _timer?.cancel();
    if (mode == ProxyMode.system) {
      await refreshSystemProxy();
      // 30s is plenty for catching system proxy edits; 5s was forking reg.exe
      // 12 times per minute for a value that rarely changes.
      _timer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => refreshSystemProxy(),
      );
    } else {
      _proxyInfo = const ProxyInfo();
    }
  }

  Future<void> refreshSystemProxy() async {
    if (!Platform.isWindows) {
      _proxyInfo = _proxyFromEnvironment();
      return;
    }
    try {
      final result = await Process.run('reg', [
        'query',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      ]);
      final output = '${result.stdout}\n${result.stderr}';
      if (!output.contains(
        RegExp(r'ProxyEnable\s+REG_DWORD\s+0x1', caseSensitive: false),
      )) {
        _proxyInfo = const ProxyInfo();
        return;
      }
      final server = _registryValue(output, 'ProxyServer');
      if (server == null || server.isEmpty) {
        _proxyInfo = const ProxyInfo();
        return;
      }
      final override = _registryValue(output, 'ProxyOverride');
      final noProxy = [
        if (override != null && override.isNotEmpty) ...override.split(';'),
        'localhost',
        '127.0.0.1',
        '::1',
      ].where((item) => item.isNotEmpty).join(',');
      _proxyInfo = ProxyInfo(
        url: _normalizeProxyServer(server),
        noProxy: noProxy,
      );
    } catch (_) {
      _proxyInfo = const ProxyInfo();
    }
  }

  String? _registryValue(String output, String valueName) {
    final match = RegExp(
      '$valueName\\s+REG_[^\\s]+\\s+(.+)',
      caseSensitive: false,
    ).firstMatch(output);
    return match?.group(1)?.trim();
  }

  String _normalizeProxyServer(String value) {
    if (value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('socks://')) {
      return value;
    }
    if (value.contains('=')) {
      final map = <String, String>{};
      for (final part in value.split(';')) {
        final pieces = part.split('=');
        if (pieces.length == 2) map[pieces[0]] = pieces[1];
      }
      final host = map['http'] ?? map['socks'] ?? map['https'];
      if (host == null) return '';
      return map.containsKey('socks') ? 'socks://$host' : 'http://$host';
    }
    return 'http://$value';
  }

  ProxyInfo _proxyFromEnvironment() {
    final env = Platform.environment;
    final url =
        env['HTTPS_PROXY'] ??
        env['HTTP_PROXY'] ??
        env['https_proxy'] ??
        env['http_proxy'];
    if (url == null || url.isEmpty) return const ProxyInfo();
    return ProxyInfo(
      url: url,
      noProxy: env['NO_PROXY'] ?? env['no_proxy'] ?? '',
    );
  }

  String? findProxy(Uri uri) {
    if (!_proxyInfo.enabled) return null;
    if (_shouldBypass(uri.host)) return 'DIRECT';
    return 'PROXY ${_proxyInfo.url.replaceFirst(RegExp(r'^[a-zA-Z]+://'), '')}';
  }

  bool _shouldBypass(String host) {
    return _proxyInfo.noProxy
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .any(
          (item) =>
              item == host ||
              (item.startsWith('*.') && host.endsWith(item.substring(1))),
        );
  }

  void dispose() {
    _timer?.cancel();
  }
}

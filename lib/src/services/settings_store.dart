import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/launcher_models.dart';

class SettingsStore {
  SettingsStore(this._prefs);

  static const _downloadPathKey = 'downloadPath';
  static const _downloadTaskKey = 'download-task';
  static const _closeChoiceKey = 'close-choice';
  static const _proxyConfigKey = 'proxy-config';
  static const _cdnSourceKey = 'cdn-source';
  static const _protonSelectedKey = 'proton-selected';
  static const _protonLocalPathKey = 'proton-local-path';
  static const _protonPrefixPathKey = 'proton-prefix-path';
  static const _reduceEffectsKey = 'reduce-effects';
  static const _backgroundCacheCrcKey = 'bg-cache-crc';

  // Legacy: previously stored entire base64 image blobs. Cleaned up below
  // so registry / shared_preferences doesn't keep multi-MB strings.
  static const _legacyImageCachePrefix = 'image-cache:';

  final SharedPreferences _prefs;

  static Future<SettingsStore> create() async {
    final prefs = await SharedPreferences.getInstance();
    // Best-effort migration of legacy base64 image blobs.
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(_legacyImageCachePrefix)) {
        await prefs.remove(key);
      }
    }
    return SettingsStore(prefs);
  }

  String get downloadPath => _prefs.getString(_downloadPathKey) ?? '';
  Future<void> setDownloadPath(String value) =>
      _prefs.setString(_downloadPathKey, value);
  Future<void> clearDownloadPath() => _prefs.remove(_downloadPathKey);

  String get closeChoice => _prefs.getString(_closeChoiceKey) ?? 'minimize';
  Future<void> setCloseChoice(String value) =>
      _prefs.setString(_closeChoiceKey, value);

  ProxyMode get proxyMode {
    return (_prefs.getString(_proxyConfigKey) ?? 'direct') == 'system'
        ? ProxyMode.system
        : ProxyMode.direct;
  }

  Future<void> setProxyMode(ProxyMode mode) =>
      _prefs.setString(_proxyConfigKey, mode.name);

  CdnSource get cdnSource {
    final value = _prefs.getString(_cdnSourceKey) ?? 'localized';
    return CdnSource.values.firstWhere(
      (e) => e.name == value,
      orElse: () => CdnSource.localized,
    );
  }

  Future<void> setCdnSource(CdnSource value) =>
      _prefs.setString(_cdnSourceKey, value.name);

  bool get reduceEffects => _prefs.getBool(_reduceEffectsKey) ?? false;
  Future<void> setReduceEffects(bool value) =>
      _prefs.setBool(_reduceEffectsKey, value);

  String get protonSelectedId => _prefs.getString(_protonSelectedKey) ?? '';
  Future<void> setProtonSelectedId(String value) =>
      _prefs.setString(_protonSelectedKey, value);
  Future<void> clearProtonSelectedId() => _prefs.remove(_protonSelectedKey);

  String get protonLocalPath => _prefs.getString(_protonLocalPathKey) ?? '';
  Future<void> setProtonLocalPath(String value) =>
      _prefs.setString(_protonLocalPathKey, value);

  String get protonPrefixPath => _prefs.getString(_protonPrefixPathKey) ?? '';
  Future<void> setProtonPrefixPath(String value) =>
      _prefs.setString(_protonPrefixPathKey, value);

  DownloadTask? get downloadTask {
    final raw = _prefs.getString(_downloadTaskKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return DownloadTask.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      _prefs.remove(_downloadTaskKey);
      return null;
    }
  }

  Future<void> setDownloadTask(DownloadTask task) {
    return _prefs.setString(_downloadTaskKey, jsonEncode(task.toJson()));
  }

  Future<void> clearDownloadTask() => _prefs.remove(_downloadTaskKey);

  /// CRC of the most-recently downloaded background image. The bytes
  /// themselves live on disk under `<appSupport>/cache/bg-<crc>.bin` —
  /// SharedPreferences only retains the key.
  String get backgroundCacheCrc =>
      _prefs.getString(_backgroundCacheCrcKey) ?? '';
  Future<void> setBackgroundCacheCrc(String crc) =>
      _prefs.setString(_backgroundCacheCrcKey, crc);
}

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/hash_utils.dart';
import 'proxy_service.dart';

class LauncherApi {
  LauncherApi(this._proxyService)
    : _dio = Dio(
        BaseOptions(
          baseUrl: launcherApiBaseUrl,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          headers: {'Content-Type': 'application/json;charset=UTF-8'},
        ),
      ) {
    _dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.findProxy = (uri) => _proxyService.findProxy(uri) ?? 'DIRECT';
        return client;
      },
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.extra['download'] == true) {
            handler.next(options);
            return;
          }
          final info = await PackageInfo.fromPlatform();
          final data = options.data == null ? '' : jsonEncode(options.data);
          options.headers['Authorization'] = launcherAuthorization(
            data: data,
            version: info.version,
          );
          handler.next(options);
        },
      ),
    );
  }

  final ProxyService _proxyService;
  final Dio _dio;
  CdnSource _cdnSource = CdnSource.localized;

  Future<GameInfo> requestGameInfo() async {
    final response = await _dio.get('/api/launcher/game/config');
    return GameInfo.fromJson(_payload(response.data));
  }

  Future<ClientInfo> requestClientInfo() async {
    final response = await _dio.get('/api/launcher/base/config');
    return ClientInfo.fromJson(_payload(response.data));
  }

  Future<Map<String, dynamic>> requestBannerAndNews() async {
    final response = await _dio.get('/api/launcher/operations/resource');
    return _payload(response.data);
  }

  Future<Map<String, dynamic>> requestMedia() async {
    final response = await _dio.get('/api/launcher/social/media/resource');
    return _payload(response.data);
  }

  Future<CdnInfo> requestDomain() async {
    final response = await _dio.get('/api/launcher/advanced/game/download/cdn');
    final replaced =
        jsonDecode(_replaceCdn(jsonEncode(_payload(response.data))))
            as Map<String, dynamic>;
    return CdnInfo.fromJson(replaced);
  }

  Future<String> requestManifestUrl({
    required String version,
    required String path,
  }) async {
    final encoded = Uri.encodeFull(
      '/api/launcher/game/config/json?version=$version&file_path=$path',
    );
    final response = await _dio.get(encoded);
    final url = _payload(response.data)['url']?.toString() ?? '';
    if (url.isEmpty) return '';
    return '${_replaceCdn(url)}?nocache=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<Map<String, dynamic>> requestManifest(String url) async {
    final response = await _dio.get(
      url,
      options: Options(extra: {'download': true}),
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<String> requestImageBase64(String url) async {
    final response = await _dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        extra: {'download': true},
      ),
    );
    final contentType = response.headers.value('content-type') ?? 'image/png';
    return 'data:$contentType;base64,${base64Encode(response.data ?? const [])}';
  }

  Dio get downloadClient => _dio;

  void setCdnSource(CdnSource source) {
    _cdnSource = source;
  }

  Map<String, dynamic> _payload(dynamic data) {
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final nested = map['data'];
      if (nested is Map) return Map<String, dynamic>.from(nested);
      return map;
    }
    return <String, dynamic>{};
  }

  String _replaceCdn(String value) {
    if (_cdnSource == CdnSource.original) {
      return value;
    }
    return value.replaceAll(originalCdnHost, replacementCdnHost);
  }
}

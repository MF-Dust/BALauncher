import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:balauncher/src/constants.dart';
import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/download_service.dart';
import 'package:balauncher/src/services/launcher_api.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/services/proxy_service.dart';
import 'package:balauncher/src/utils/crc64.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('download service resumes partial files with Range requests', () async {
    final temp = _tempDir();

    final content = Uint8List.fromList(utf8.encode('hello world'));
    final rangeHeaders = <String>[];
    final server = await _TestCdnServer.start(
      files: {'/source/file.bin': content},
      onRequest: (request) {
        final range = request.headers.value(HttpHeaders.rangeHeader);
        if (range != null) rangeHeaders.add(range);
      },
    );
    addTearDown(server.close);

    final manifestService = ManifestService();
    final tmpFile = File(
      manifestService.localFilePath(
        temp.path,
        manifestService.tmpName('/file.bin'),
      ),
    );
    tmpFile.createSync(recursive: true);
    tmpFile.writeAsBytesSync(content.take(5).toList());

    final service = _downloadService(
      domain: server.domain,
      files: {'/file.bin': content},
      manifestService: manifestService,
    );

    final ok = await service.start(
      dirPath: temp.path,
      version: '1.0.0',
      basis: 'game.zip',
      gameName: 'BlueArchive',
      gameParams: const [],
      repair: false,
      onDownloadProgress: (_) {},
      onInstallProgress: (_) {},
    );

    expect(ok, isTrue);
    expect(rangeHeaders, contains('bytes=5-'));
    expect(File(p.join(temp.path, 'file.bin')).readAsBytesSync(), content);
    expect(File(p.join(temp.path, manifestFileName)).existsSync(), isTrue);
    expect(tmpFile.existsSync(), isFalse);
  });

  test('download service limits concurrent file downloads', () async {
    final temp = _tempDir();

    final files = {
      for (var i = 0; i < 18; i++)
        '/file_$i.bin': Uint8List.fromList(utf8.encode('content-$i')),
    };
    final server = await _TestCdnServer.start(
      files: {
        for (final entry in files.entries) '/source${entry.key}': entry.value,
      },
      responseDelay: const Duration(milliseconds: 80),
    );
    addTearDown(server.close);

    final service = _downloadService(domain: server.domain, files: files);
    final ok = await service.start(
      dirPath: temp.path,
      version: '1.0.0',
      basis: 'game.zip',
      gameName: 'BlueArchive',
      gameParams: const [],
      repair: false,
      onDownloadProgress: (_) {},
      onInstallProgress: (_) {},
    );

    expect(ok, isTrue);
    expect(server.maxActiveRequests, lessThanOrEqualTo(10));
    expect(server.maxActiveRequests, greaterThan(1));
  });

  test('download service retries a file after CRC failure', () async {
    final temp = _tempDir();

    final good = Uint8List.fromList(utf8.encode('correct'));
    var requests = 0;
    final server = await _TestCdnServer.start(
      files: {'/source/file.bin': good},
      bodyOverride: (request, body) {
        requests++;
        if (requests == 1) {
          return Uint8List.fromList(utf8.encode('invalid'));
        }
        return body;
      },
    );
    addTearDown(server.close);

    final service = _downloadService(
      domain: server.domain,
      files: {'/file.bin': good},
    );

    final ok = await service.start(
      dirPath: temp.path,
      version: '1.0.0',
      basis: 'game.zip',
      gameName: 'BlueArchive',
      gameParams: const [],
      repair: false,
      onDownloadProgress: (_) {},
      onInstallProgress: (_) {},
    );

    expect(ok, isTrue);
    expect(requests, greaterThanOrEqualTo(2));
    expect(File(p.join(temp.path, 'file.bin')).readAsBytesSync(), good);
  });

  test('download service maps manifest failures to manifest errors', () async {
    final temp = _tempDir();

    final service = DownloadService(
      api: _FakeLauncherApi(
        cdn: const CdnInfo(primary: 'https://cdn.example.test', backup: ''),
        manifestError: Exception('manifest down'),
      ),
      manifestService: ManifestService(),
    );

    await expectLater(
      service.start(
        dirPath: temp.path,
        version: '1.0.0',
        basis: 'game.zip',
        gameName: 'BlueArchive',
        gameParams: const [],
        repair: false,
        onDownloadProgress: (_) {},
        onInstallProgress: (_) {},
      ),
      throwsA(
        isA<DownloadFailure>().having(
          (error) => error.kind,
          'kind',
          LauncherErrorKind.manifest,
        ),
      ),
    );
  });

  test('download service maps missing CDN domains to network errors', () async {
    final temp = _tempDir();

    final service = _downloadService(
      domain: '',
      files: {'/file.bin': Uint8List.fromList(utf8.encode('content'))},
    );

    await expectLater(
      service.start(
        dirPath: temp.path,
        version: '1.0.0',
        basis: 'game.zip',
        gameName: 'BlueArchive',
        gameParams: const [],
        repair: false,
        onDownloadProgress: (_) {},
        onInstallProgress: (_) {},
      ),
      throwsA(
        isA<DownloadFailure>().having(
          (error) => error.kind,
          'kind',
          LauncherErrorKind.network,
        ),
      ),
    );
  });
}

Directory _tempDir() {
  final temp = Directory.systemTemp.createTempSync('balauncher_download_');
  addTearDown(() => _deleteTemp(temp));
  return temp;
}

Future<void> _deleteTemp(Directory temp) async {
  for (var attempt = 0; attempt < 5; attempt++) {
    try {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
      return;
    } on FileSystemException {
      if (attempt == 4) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }
}

DownloadService _downloadService({
  required String domain,
  required Map<String, Uint8List> files,
  ManifestService? manifestService,
}) {
  final service = manifestService ?? ManifestService();
  return DownloadService(
    api: _FakeLauncherApi(
      cdn: CdnInfo(primary: domain, backup: ''),
      manifest: _manifestJson(files),
    ),
    manifestService: service,
  );
}

Map<String, dynamic> _manifestJson(Map<String, Uint8List> files) {
  return {
    'name': gameTag,
    'version': '1.0.0',
    'basis': 'game.zip',
    'source': 'source',
    'files': [
      for (final entry in files.entries)
        {
          'path': entry.key,
          'size': entry.value.length.toString(),
          'hash': Crc64Ecma.convertBytes(entry.value).toUnsigned(64).toString(),
        },
    ],
  };
}

class _FakeLauncherApi extends LauncherApi {
  _FakeLauncherApi({
    required this.cdn,
    this.manifest = const {},
    this.manifestError,
  }) : _client = Dio(),
       super(ProxyService());

  final CdnInfo cdn;
  final Map<String, dynamic> manifest;
  final Object? manifestError;
  final Dio _client;

  @override
  Dio get downloadClient => _client;

  @override
  Future<CdnInfo> requestDomain() async => cdn;

  @override
  Future<String> requestManifestUrl({
    required String version,
    required String path,
  }) async {
    if (manifestError != null) throw manifestError!;
    return 'manifest://latest';
  }

  @override
  Future<Map<String, dynamic>> requestManifest(String url) async {
    if (manifestError != null) throw manifestError!;
    return manifest;
  }
}

class _TestCdnServer {
  _TestCdnServer._(this._server, this.domain, this._maxActiveRequests);

  final HttpServer _server;
  final String domain;
  final int Function() _maxActiveRequests;

  int get maxActiveRequests => _maxActiveRequests();

  static Future<_TestCdnServer> start({
    required Map<String, Uint8List> files,
    Duration responseDelay = Duration.zero,
    void Function(HttpRequest request)? onRequest,
    Uint8List Function(HttpRequest request, Uint8List body)? bodyOverride,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var activeRequests = 0;
    var maxActiveRequests = 0;

    Future<void> handle(HttpRequest request) async {
      activeRequests++;
      if (activeRequests > maxActiveRequests) {
        maxActiveRequests = activeRequests;
      }
      try {
        onRequest?.call(request);
        final original = files[request.uri.path];
        if (original == null) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        if (responseDelay > Duration.zero) {
          await Future<void>.delayed(responseDelay);
        }
        final body = bodyOverride?.call(request, original) ?? original;
        final range = request.headers.value(HttpHeaders.rangeHeader);
        final start = _rangeStart(range);
        final payload = start == null ? body : body.sublist(start);
        request.response.statusCode = start == null
            ? HttpStatus.ok
            : HttpStatus.partialContent;
        request.response.headers.contentLength = payload.length;
        request.response.add(payload);
        await request.response.close();
      } finally {
        activeRequests--;
      }
    }

    unawaited(() async {
      await for (final request in server) {
        unawaited(handle(request));
      }
    }());
    return _TestCdnServer._(
      server,
      'http://${InternetAddress.loopbackIPv4.address}:${server.port}',
      () => maxActiveRequests,
    );
  }

  Future<void> close() => _server.close(force: true);

  static int? _rangeStart(String? value) {
    if (value == null || !value.startsWith('bytes=')) return null;
    final start = int.tryParse(value.substring(6).split('-').first);
    return start == null || start < 0 ? null : start;
  }
}

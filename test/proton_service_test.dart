import 'dart:io';

import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/host_platform.dart';
import 'package:balauncher/src/services/process_service.dart';
import 'package:balauncher/src/services/proton_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('proton service validates local proton directories', () {
    final temp = Directory.systemTemp.createTempSync('balauncher_proton_');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final protonDir = Directory(p.join(temp.path, 'GE-Proton'))..createSync();
    File(p.join(protonDir.path, 'proton')).writeAsStringSync('#!/bin/sh');

    final service = ProtonService(
      platform: const _FakeHostPlatform(isLinux: true),
      rootDirectory: temp,
    );

    expect(service.isValidProtonPath(protonDir.path), isTrue);
    expect(service.isValidProtonPath(p.join(temp.path, 'missing')), isFalse);
  });

  test('proton service detects umu-run through process service', () async {
    final service = ProtonService(
      platform: const _FakeHostPlatform(isLinux: true),
      process: _FakeProcessService(whichPath: '/usr/bin/umu-run'),
    );

    final status = await service.detectUmu();

    expect(status.available, isTrue);
    expect(status.path, '/usr/bin/umu-run');
  });

  test('proton install reports checksum mismatch and cleans staging', () async {
    final temp = Directory.systemTemp.createTempSync('balauncher_proton_');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    server.listen((request) {
      if (request.uri.path.endsWith('.sha512sum')) {
        request.response.write(
          '${List.filled(128, '0').join()}  proton.tar.gz',
        );
      } else {
        request.response.add([1, 2, 3, 4]);
      }
      request.response.close();
    });
    final base = 'http://${server.address.host}:${server.port}';
    final service = ProtonService(
      client: Dio(),
      platform: const _FakeHostPlatform(isLinux: true),
      rootDirectory: temp,
    );
    final release = ProtonRelease(
      provider: ProtonProvider.protonGe,
      version: 'GE-Proton-Test',
      displayName: 'GE-Proton-Test',
      archiveName: 'proton.tar.gz',
      archiveUrl: '$base/proton.tar.gz',
      checksumUrl: '$base/proton.sha512sum',
      htmlUrl: base,
      sizeBytes: 4,
    );

    await expectLater(
      service.installRelease(release, onProgress: (_) {}),
      throwsA(
        isA<ProtonFailure>().having(
          (error) => error.kind,
          'kind',
          LauncherErrorKind.protonChecksumFailed,
        ),
      ),
    );
    expect(
      Directory(p.join(temp.path, 'proton')).listSync().where(
        (entity) => p.basename(entity.path).startsWith('.staging'),
      ),
      isEmpty,
    );
  });
}

class _FakeHostPlatform extends HostPlatform {
  const _FakeHostPlatform({required this.isLinux});

  @override
  final bool isLinux;

  @override
  bool get isWindows => !isLinux;
}

class _FakeProcessService extends ProcessService {
  _FakeProcessService({required this.whichPath});

  final String whichPath;

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
  }) async {
    return ProcessResult(1, 0, '$whichPath\n', '');
  }
}

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../constants.dart';

String md5Hex(String value) => md5.convert(utf8.encode(value)).toString();

String objectHashBase64(Map<String, dynamic> object) {
  final joined = object.values
      .map((value) {
        if (value is List) return value.join(',');
        return value?.toString() ?? '';
      })
      .join(';');
  return base64Encode(md5.convert(utf8.encode(joined)).bytes);
}

String launcherAuthorization({required String data, required String version}) {
  final head = <String, dynamic>{
    'game_tag': gameTag,
    'time': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    'version': version,
  };
  final headJson = jsonEncode(head);
  final sign = md5Hex('$headJson$data$launcherAuthSalt');
  return jsonEncode({'head': head, 'sign': sign});
}

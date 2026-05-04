import 'dart:io';
import 'dart:typed_data';

typedef CrcProgress = void Function(double progress);

class Crc64Ecma {
  Crc64Ecma._();

  static const int _poly = 0xC96C5795D7870F42;
  static const int _mask = 0xFFFFFFFFFFFFFFFF;
  // Uint64List avoids boxing the lookup table entries — the inner CRC loop
  // is the hottest path during full-game hash verification (multi-GB).
  static final Uint64List _table = _buildTable();

  static Uint64List _buildTable() {
    final table = Uint64List(256);
    for (var index = 0; index < 256; index++) {
      var crc = index;
      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 1) == 1) {
          crc = (_poly ^ (crc >>> 1)) & _mask;
        } else {
          crc = (crc >>> 1) & _mask;
        }
      }
      table[index] = crc;
    }
    return table;
  }

  static int convertBytes(Uint8List bytes, [int previous = 0]) {
    var crc = previous;
    for (final byte in bytes) {
      crc = _table[(crc ^ byte) & 0xff] ^ (crc >>> 8);
      crc &= _mask;
    }
    return crc;
  }

  static Future<String> file(File file, {CrcProgress? onProgress}) async {
    final length = await file.length();
    var read = 0;
    var crc = 0;
    await for (final chunk in file.openRead()) {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      crc = convertBytes(bytes, crc);
      read += bytes.length;
      if (length > 0) {
        onProgress?.call(read / length * 100);
      }
    }
    return crc.toUnsigned(64).toString();
  }
}

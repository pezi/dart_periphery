// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import '../i2c.dart';
import 'utils/byte_buffer.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-NFC_Tag/
// https://www.st.com/resource/en/datasheet/m24lr64e-r.pdf

/// Default address of the user memory of the [NFCtag].
const int nfcTagDefaultI2Caddress = 0x53;

/// Size of the user memory of a M24LR64E-R in bytes
const int nfcTagMemorySize = 8192;

/// NFC Forum URI record prefix codes
const Map<int, String> _uriPrefixes = {
  0x00: '',
  0x01: 'http://www.',
  0x02: 'https://www.',
  0x03: 'http://',
  0x04: 'https://',
  0x05: 'tel:',
  0x06: 'mailto:',
};

/// Kind of the content of a [NFCtag]
enum NFCtagKind {
  /// No NDEF message
  empty,

  /// NDEF text record
  text,

  /// NDEF URI record
  uri,

  /// Other content, [NFCtagContent.value] is a hex dump
  data
}

/// Content of a [NFCtag]: the first record of the NDEF message.
class NFCtagContent {
  final NFCtagKind kind;

  /// Text, URI or the hex dump of other data, empty for an empty tag.
  final String value;

  const NFCtagContent(this.kind, [this.value = '']);

  /// Cap for the hex dump of data, which is not a text or URI record
  static const int dataHexCap = 64;

  factory NFCtagContent._data(List<int> data) {
    var buf = StringBuffer();
    for (var byte in data.take(dataHexCap)) {
      buf.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    return NFCtagContent(NFCtagKind.data, buf.toString());
  }

  /// Parses the start of the tag memory: the capability container of a
  /// NFC Forum Type 5 tag, followed by a TLV stream with the NDEF message.
  ///
  /// Content which fails to parse is reported as [NFCtagKind.data] with a
  /// hex dump, so it is visible that something was written.
  factory NFCtagContent.parse(List<int> data) {
    const empty = NFCtagContent(NFCtagKind.empty);
    if (data.length < 4 || (data[0] != 0xE1 && data[0] != 0xE2)) {
      if (data.every((byte) => byte == 0x00 || byte == 0xFF)) {
        return empty;
      }
      return NFCtagContent._data(data);
    }
    // first byte after the 4 byte capability container
    var offset = 4;
    while (offset < data.length) {
      var tlv = data[offset];
      if (tlv == 0x00) {
        // padding
        ++offset;
        continue;
      }
      if (tlv == 0xFE) {
        // terminator: no NDEF message
        return empty;
      }
      if (offset + 1 >= data.length) {
        return empty;
      }
      if (tlv != 0x03) {
        // unknown TLV: skip
        offset += 2 + data[offset + 1];
        continue;
      }
      // NDEF message: 1 byte length, or 0xFF and 2 byte big endian length
      var length = data[offset + 1];
      offset += 2;
      if (length == 0xFF) {
        if (offset + 2 > data.length) {
          return empty;
        }
        length = data[offset] << 8 | data[offset + 1];
        offset += 2;
      }
      if (length == 0) {
        return empty;
      }
      if (offset + length > data.length) {
        // truncated by the scan window
        return NFCtagContent._data(data.sublist(offset));
      }
      return NFCtagContent.parseRecord(data.sublist(offset, offset + length));
    }
    return empty;
  }

  /// Parses the first record of a NDEF [message].
  factory NFCtagContent.parseRecord(List<int> message) {
    try {
      var flags = message[0];
      var tnf = flags & 0x07;
      var shortRecord = flags & 0x10 != 0;
      var hasId = flags & 0x08 != 0;
      var typeLength = message[1];
      var offset = 2;
      int payloadLength;
      if (shortRecord) {
        payloadLength = message[offset++];
      } else {
        payloadLength = message[offset] << 24 |
            message[offset + 1] << 16 |
            message[offset + 2] << 8 |
            message[offset + 3];
        offset += 4;
      }
      var idLength = hasId ? message[offset++] : 0;
      var type = message.sublist(offset, offset + typeLength);
      offset += typeLength + idLength;
      if (offset + payloadLength > message.length) {
        return NFCtagContent._data(
            message.sublist(min(offset, message.length)));
      }
      var payload = message.sublist(offset, offset + payloadLength);
      var wellKnown = tnf == 0x01 && type.length == 1;
      if (wellKnown && type[0] == 0x54) {
        // T: status byte, language code, text
        var status = payload[0];
        var text = payload.sublist(1 + (status & 0x3F));
        return NFCtagContent(
            NFCtagKind.text,
            status & 0x80 != 0
                ? _decodeUtf16(text)
                : utf8.decode(text, allowMalformed: true));
      }
      if (wellKnown && type[0] == 0x55) {
        // U: prefix code, rest of the URI
        return NFCtagContent(
            NFCtagKind.uri,
            (_uriPrefixes[payload[0]] ?? '') +
                utf8.decode(payload.sublist(1), allowMalformed: true));
      }
      return NFCtagContent._data(payload);
    } on RangeError {
      return NFCtagContent._data(message);
    }
  }

  static int min(int a, int b) => a < b ? a : b;

  /// UTF-16 with an optional byte order mark, big endian by default
  static String _decodeUtf16(List<int> bytes) {
    var bigEndian = true;
    var start = 0;
    if (bytes.length >= 2) {
      if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
        bigEndian = false;
        start = 2;
      } else if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
        start = 2;
      }
    }
    var units = <int>[];
    for (var i = start; i + 1 < bytes.length; i += 2) {
      units.add(bigEndian
          ? bytes[i] << 8 | bytes[i + 1]
          : bytes[i + 1] << 8 | bytes[i]);
    }
    return String.fromCharCodes(units);
  }

  @override
  bool operator ==(Object other) =>
      other is NFCtagContent && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);

  @override
  String toString() => 'NFCtagContent [kind=${kind.name}, value=$value]';

  /// Returns a [NFCtagContent] as a JSON string.
  String toJSON() {
    if (kind == NFCtagKind.empty) {
      return '{"kind":"empty"}';
    }
    return '{"kind":"${kind.name}","value":${jsonEncode(value)}}';
  }
}

/// Grove NFC Tag - a passive dual-interface EEPROM ST M24LR64E-R with 8 KB.
///
/// A phone or a NFC writer stores a NDEF message over the ISO 15693 RF
/// interface, this class reads the same memory over I2C.
///
/// See for more
/// * [NFC tag example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_nfc_tag.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/nfc_tag.dart)
/// * [Datasheet](https://www.st.com/resource/en/datasheet/m24lr64e-r.pdf)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-NFC_Tag/)
class NFCtag {
  final I2C i2c;
  final int i2cAddress;

  /// Bytes of the memory scanned for the NDEF message by [readContent]
  int scanLength = 256;

  /// Bytes per I2C transfer
  static const int _chunk = 32;

  /// Creates a NFC tag instance that uses the [i2c] bus with the optional
  /// [i2cAddress].
  NFCtag(this.i2c, [this.i2cAddress = nfcTagDefaultI2Caddress]);

  /// Reads [length] bytes of the user memory starting at [offset].
  List<int> readMemory(int offset, int length) {
    if (offset < 0 || length < 0 || offset + length > nfcTagMemorySize) {
      throw ArgumentError(
          'Invalid memory range: offset $offset, length $length');
    }
    var data = <int>[];
    while (data.length < length) {
      var len = length - data.length;
      data.addAll(i2c.readBytesReg(
          i2cAddress,
          offset + data.length,
          len > _chunk ? _chunk : len,
          BitOrder.msbFirst,
          RegisterWidth.bits16));
    }
    return data;
  }

  /// Reads and parses the NDEF message of the tag.
  NFCtagContent readContent() {
    return NFCtagContent.parse(readMemory(0, scanLength));
  }
}

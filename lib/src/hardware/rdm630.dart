// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../serial.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-125KHz_RFID_Reader/

const int _stx = 0x02;
const int _etx = 0x03;

/// 10 data characters and 2 checksum characters
const int _frameHexChars = 12;

/// Parser for the frames of a RDM630/RDM6300 style 125 kHz RFID reader.
///
/// Frame format:
///
///     STX 0x02 | 10 ASCII hex data chars | 2 ASCII hex checksum chars | ETX 0x03
///
/// The checksum byte is the XOR of the five data bytes.
class RDM630parser {
  /// null: waiting for STX, else the collected hex characters
  List<int>? _frame;

  /// Advances the parser by one [byte] and returns the tag as a string of
  /// 10 upper case hex characters, if this byte completes a valid frame.
  String? feed(int byte) {
    if (byte == _stx) {
      // resync, also on a second STX
      _frame = [];
      return null;
    }
    var frame = _frame;
    if (frame == null) {
      // noise outside of a frame
      return null;
    }
    if (byte == _etx) {
      _frame = null;
      if (frame.length == _frameHexChars) {
        var text = String.fromCharCodes(frame).toUpperCase();
        if (isChecksumValid(text)) {
          return text.substring(0, 10);
        }
      }
      return null;
    }
    if (_isHex(byte)) {
      frame.add(byte);
      if (frame.length > _frameHexChars) {
        // overflow: wait for the next STX
        _frame = null;
      }
    } else {
      // noise inside of a frame
      _frame = null;
    }
    return null;
  }

  /// Feeds all [bytes] and returns the tag of the last valid frame, or
  /// null if no frame was completed.
  String? feedAll(List<int> bytes) {
    String? result;
    for (var byte in bytes) {
      result = feed(byte) ?? result;
    }
    return result;
  }

  /// Drops a partly received frame.
  void reset() {
    _frame = null;
  }

  static bool _isHex(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x46) ||
      (c >= 0x61 && c <= 0x66);

  /// Checks the 12 hex characters of a [frame]: the XOR of the five data
  /// bytes must be equal to the checksum byte.
  static bool isChecksumValid(String frame) {
    if (frame.length != _frameHexChars) {
      return false;
    }
    var checksum = 0;
    for (var i = 0; i < _frameHexChars; i += 2) {
      var value = int.tryParse(frame.substring(i, i + 2), radix: 16);
      if (value == null) {
        return false;
      }
      checksum ^= value;
    }
    // data bytes XOR checksum byte
    return checksum == 0;
  }
}

/// Grove 125KHz RFID Reader and other RDM630/RDM6300 style readers for
/// EM4100 tags, connected to a serial port with 9600 baud.
///
/// The jumper of the Grove reader must be set to the UART mode, not to
/// Wiegand.
///
/// The reader repeats the frame while a tag is held near the antenna.
/// [readTag] returns every repeated frame, [readNewTag] suppresses the
/// repeats of the same tag.
///
/// See for more
/// * [RDM630 example code](https://github.com/pezi/dart_periphery/blob/main/example/serial_rfid.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/rdm630.dart)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-125KHz_RFID_Reader/)
class RDM630 {
  final Serial serial;
  final bool _ownsSerial;
  final RDM630parser _parser = RDM630parser();

  /// Period in which [readNewTag] suppresses the repeats of the same tag.
  Duration repeatSuppression = const Duration(seconds: 2);

  String? _lastTag;
  final Stopwatch _sinceLastTag = Stopwatch();

  /// Opens the serial port [path] with 9600 baud, e.g. `/dev/serial0` for a
  /// Raspberry Pi.
  RDM630(String path)
      : serial = Serial(path, Baudrate.b9600),
        _ownsSerial = true;

  /// Creates a reader instance for an opened [serial] port, which must be
  /// configured to 9600 baud, 8 data bits, no parity and 1 stop bit.
  RDM630.serial(this.serial) : _ownsSerial = false;

  /// Reads the data received within [timeoutMillis] ms and returns the tag
  /// of the last valid frame as a string of 10 upper case hex characters,
  /// or null if no tag was scanned. A [timeoutMillis] of 0 reads only the
  /// data, which is already waiting.
  String? readTag([int timeoutMillis = 100]) {
    var event = serial.read(64, timeoutMillis);
    if (event.count == 0) {
      return null;
    }
    return _parser.feedAll(event.data);
  }

  /// Like [readTag], but the repeated frames of a tag held near the
  /// antenna are reported only once per [repeatSuppression].
  String? readNewTag([int timeoutMillis = 100]) {
    var tag = readTag(timeoutMillis);
    if (tag == null) {
      return null;
    }
    var repeated = tag == _lastTag &&
        _sinceLastTag.isRunning &&
        _sinceLastTag.elapsed < repeatSuppression;
    _lastTag = tag;
    _sinceLastTag
      ..reset()
      ..start();
    return repeated ? null : tag;
  }

  /// Releases the serial port, if it was opened by this instance.
  void dispose() {
    if (_ownsSerial) {
      serial.dispose();
    }
  }
}

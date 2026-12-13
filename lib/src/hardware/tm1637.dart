// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import '../gpio.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-4-Digit_Display/
// https://www.mcielectronics.cl/website_MCI/static/documents/Datasheet_TM1637.pdf

/// Number of digits of the Grove 4-Digit Display.
const int tm1637Digits = 4;

/// Brightest level of the [TM1637], the dimmest level is 0 - still lit.
const int tm1637MaxBrightness = 7;

/// Default brightness of the [TM1637].
const int tm1637DefaultBrightness = 3;

/// Segment bit of the colon, wired to the second digit of the
/// Grove 4-Digit Display.
const int tm1637SegmentColon = 0x80;

/// Segment pattern of a lone middle segment: `-`
const int tm1637SegmentDash = 0x40;

/// Segment pattern of an empty digit.
const int tm1637SegmentBlank = 0x00;

/// Data command: write to the display register, auto increment address
const int _cmdData = 0x40;

/// Address command: address of the first digit
const int _cmdAddress = 0xC0;

/// Display control command: display off, the lower 3 bits are the brightness
const int _cmdDisplay = 0x80;

/// Display control flag: display on
const int _displayOn = 0x08;

/// Segment patterns of the digits 0-9 and A-F, bit order gfedcba
const List<int> _segmentDigits = [
  0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, // 0-7
  0x7F, 0x6F, 0x77, 0x7C, 0x39, 0x5E, 0x79, 0x71 // 8-F
];

/// Segment patterns of additional characters, bit order gfedcba
const Map<String, int> _segmentChars = {
  ' ': tm1637SegmentBlank,
  '-': tm1637SegmentDash,
  '_': 0x08,
  '°': 0x63,
  'G': 0x3D,
  'H': 0x76,
  'h': 0x74,
  'I': 0x06,
  'J': 0x1E,
  'L': 0x38,
  'N': 0x54,
  'n': 0x54,
  'O': 0x3F,
  'o': 0x5C,
  'P': 0x73,
  'R': 0x50,
  'r': 0x50,
  'S': 0x6D,
  'T': 0x78,
  't': 0x78,
  'U': 0x3E,
  'u': 0x1C,
  'Y': 0x6E,
};

/// [TM1637] exception
class TM1637exception implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  TM1637exception(this.errorMsg);
}

/// TM1637 - LED driver of the Grove 4-Digit Display, a 7-segment display
/// with 4 digits and a colon.
///
/// The TM1637 speaks a proprietary two-wire protocol: start/stop conditions
/// like I2C, but LSB-first bytes and no device address. Therefore the chip
/// can not be connected to an I2C bus, the protocol is bit-banged on two
/// GPIO lines - CLK and DIO.
///
/// The acknowledge of the chip is not evaluated: DIO is driven low during
/// the ACK slot, the same level the chip asserts. A missing or wrongly wired
/// display is not detected.
///
/// See for more
/// * [TM1637 example code](https://github.com/pezi/dart_periphery/blob/main/example/gpio_tm1637.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/tm1637.dart)
/// * [Datasheet](https://www.mcielectronics.cl/website_MCI/static/documents/Datasheet_TM1637.pdf)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-4-Digit_Display/)
class TM1637 {
  final GPIO _clk;
  final GPIO _dio;

  int _brightness = tm1637DefaultBrightness;
  bool _on = true;
  bool _disposed = false;

  /// Segment patterns currently shown by the display.
  final List<int> _segments = List.filled(tm1637Digits, tm1637SegmentBlank);

  /// Pause in µs after each change of the clock line. The TM1637 has no
  /// minimum clock speed and a maximum of about 250 kHz. 0 disables the
  /// pause, the duration of a GPIO write is then the only delay.
  int halfClockDelay = 3;

  /// Creates a TM1637 instance with the lines [clkLine] and [dioLine] of
  /// the GPIO [chip]. The display is cleared.
  factory TM1637(int clkLine, int dioLine, [int chip = 0]) {
    if (clkLine == dioLine) {
      throw TM1637exception('CLK and DIO line are the same');
    }
    // idle state of the bus: both lines high
    var clk = GPIO(clkLine, GPIOdirection.gpioDirOutHigh, chip);
    GPIO dio;
    try {
      dio = GPIO(dioLine, GPIOdirection.gpioDirOutHigh, chip);
    } catch (_) {
      clk.dispose();
      rethrow;
    }
    var display = TM1637._(clk, dio);
    try {
      display.clear();
    } catch (_) {
      display.dispose();
      rethrow;
    }
    return display;
  }

  TM1637._(this._clk, this._dio);

  // ------------------------------------------------------------------
  // Segment encoding
  // ------------------------------------------------------------------

  /// Returns the segment pattern of the hex [digit] 0-15, bit order gfedcba.
  static int encodeDigit(int digit) {
    if (digit < 0 || digit > 15) {
      throw TM1637exception('Invalid digit $digit: not in the range 0-15');
    }
    return _segmentDigits[digit];
  }

  /// Returns the segment pattern of the first character of [char].
  ///
  /// Supported are the hex digits, a space, `-`, `_`, `°` and the letters
  /// `G H I J L N O P R S T U Y`, which are readable on a 7-segment display.
  static int encodeChar(String char) {
    if (char.isEmpty) {
      throw TM1637exception('Empty character');
    }
    var c = char[0];
    var pattern = _segmentChars[c];
    if (pattern != null) {
      return pattern;
    }
    var digit = int.tryParse(c, radix: 16);
    if (digit != null) {
      return _segmentDigits[digit];
    }
    throw TM1637exception("Character '$c' can not be displayed");
  }

  /// Returns the 4 segment patterns of the time [hour]:[minute] with an
  /// optional [colon].
  static List<int> encodeTime(int hour, int minute, [bool colon = true]) {
    if (hour < 0 || hour > 99) {
      throw TM1637exception('Invalid hour $hour: not in the range 0-99');
    }
    if (minute < 0 || minute > 99) {
      throw TM1637exception('Invalid minute $minute: not in the range 0-99');
    }
    return [
      _segmentDigits[hour ~/ 10],
      _segmentDigits[hour % 10] | (colon ? tm1637SegmentColon : 0),
      _segmentDigits[minute ~/ 10],
      _segmentDigits[minute % 10]
    ];
  }

  /// Returns the 4 segment patterns of the right-aligned [number] in the
  /// range -999 to 9999, optionally filled with [leadingZeros].
  static List<int> encodeNumber(int number, [bool leadingZeros = false]) {
    if (number < -999 || number > 9999) {
      throw TM1637exception(
          'Invalid number $number: not in the range -999 to 9999');
    }
    var negative = number < 0;
    var text = number.abs().toString();
    var width = negative ? tm1637Digits - 1 : tm1637Digits;
    text = text.padLeft(leadingZeros ? width : 0, '0');
    if (negative) {
      text = '-$text';
    }
    return encodeText(text.padLeft(tm1637Digits));
  }

  /// Returns the 4 segment patterns of the left-aligned [text] with up to
  /// 4 characters, see [encodeChar] for the supported characters. A `:`
  /// after the second character enables the colon, e.g. `12:34`.
  static List<int> encodeText(String text) {
    var colon = false;
    if (text.length >= 3 && text[2] == ':') {
      colon = true;
      text = text.substring(0, 2) + text.substring(3);
    }
    if (text.length > tm1637Digits) {
      throw TM1637exception(
          "Text '$text' is longer than $tm1637Digits characters");
    }
    var segments = List.filled(tm1637Digits, tm1637SegmentBlank);
    for (var i = 0; i < text.length; ++i) {
      segments[i] = encodeChar(text[i]);
    }
    if (colon) {
      segments[1] |= tm1637SegmentColon;
    }
    return segments;
  }

  // ------------------------------------------------------------------
  // Display API
  // ------------------------------------------------------------------

  /// Shows the raw [segments] patterns starting with the digit [position]
  /// 0-3. Each pattern has the bit order gfedcba, bit 7 of the second digit
  /// is the colon.
  void setSegments(List<int> segments, [int position = 0]) {
    _checkStatus();
    if (position < 0 || position + segments.length > tm1637Digits) {
      throw TM1637exception(
          'Invalid segment range: position $position, length ${segments.length}');
    }
    for (var i = 0; i < segments.length; ++i) {
      _segments[position + i] = segments[i] & 0xff;
    }
    _render();
  }

  /// Returns the segment patterns currently shown by the display.
  List<int> getSegments() => List.of(_segments);

  /// Shows the time [hour]:[minute] with an optional [colon].
  void showTime(int hour, int minute, [bool colon = true]) {
    setSegments(encodeTime(hour, minute, colon));
  }

  /// Shows the right-aligned [number] in the range -999 to 9999, optionally
  /// filled with [leadingZeros].
  void showNumber(int number, [bool leadingZeros = false]) {
    setSegments(encodeNumber(number, leadingZeros));
  }

  /// Shows the left-aligned [text] with up to 4 characters, see
  /// [encodeChar] for the supported characters. A `:` after the second
  /// character enables the colon, e.g. `12:34` or `--:--`.
  void showText(String text) {
    setSegments(encodeText(text));
  }

  /// Switches the colon on or off without changing the digits.
  void setColon(bool colon) {
    var pattern = _segments[1] & ~tm1637SegmentColon;
    setSegments([colon ? pattern | tm1637SegmentColon : pattern], 1);
  }

  /// Clears all digits and the colon.
  void clear() {
    setSegments(List.filled(tm1637Digits, tm1637SegmentBlank));
  }

  /// Sets the [brightness] in the range 0 (dimmest, but still lit) to 7.
  void setBrightness(int brightness) {
    _checkStatus();
    if (brightness < 0 || brightness > tm1637MaxBrightness) {
      throw TM1637exception(
          'Invalid brightness $brightness: not in the range 0-$tm1637MaxBrightness');
    }
    _brightness = brightness;
    _writeDisplayControl();
  }

  /// Returns the brightness in the range 0-7.
  int getBrightness() => _brightness;

  /// Switches the display on or off. The content of the display is kept.
  void setDisplayOn(bool on) {
    _checkStatus();
    _on = on;
    _writeDisplayControl();
  }

  /// Is the display switched on?
  bool isDisplayOn() => _on;

  /// Releases all internal native resources. The display keeps its content,
  /// call [clear] or [setDisplayOn] before to blank it.
  void dispose() {
    _checkStatus();
    _disposed = true;
    try {
      _clk.dispose();
    } finally {
      _dio.dispose();
    }
  }

  // ------------------------------------------------------------------
  // Bit-banged two-wire protocol
  // ------------------------------------------------------------------

  void _checkStatus() {
    if (_disposed) {
      throw TM1637exception('TM1637 is already disposed');
    }
  }

  void _delay() {
    if (halfClockDelay > 0) {
      sleep(Duration(microseconds: halfClockDelay));
    }
  }

  /// Start condition: DIO falls while CLK is high.
  void _start() {
    _dio.write(true);
    _clk.write(true);
    _delay();
    _dio.write(false);
    _delay();
    _clk.write(false);
    _delay();
  }

  /// Stop condition: DIO rises while CLK is high.
  void _stop() {
    _clk.write(false);
    _dio.write(false);
    _delay();
    _clk.write(true);
    _delay();
    _dio.write(true);
    _delay();
  }

  void _writeByte(int value) {
    // LSB first, the chip samples DIO on the rising clock edge
    for (var bit = 0; bit < 8; ++bit) {
      _clk.write(false);
      _dio.write((value >> bit) & 1 != 0);
      _delay();
      _clk.write(true);
      _delay();
    }
    // ACK slot: the chip pulls DIO low during the ninth clock pulse. DIO is
    // driven low too, so both sides assert the same level.
    _clk.write(false);
    _dio.write(false);
    _delay();
    _clk.write(true);
    _delay();
    _clk.write(false);
    _delay();
  }

  void _writeDisplayControl() {
    _start();
    _writeByte(_cmdDisplay | (_on ? _displayOn : 0) | _brightness);
    _stop();
  }

  /// Writes all digits and the display control in one burst.
  void _render() {
    _start();
    _writeByte(_cmdData);
    _stop();

    _start();
    _writeByte(_cmdAddress);
    for (var pattern in _segments) {
      _writeByte(pattern);
    }
    _stop();

    _writeDisplayControl();
  }
}

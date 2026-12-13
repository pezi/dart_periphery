// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:math';

import '../i2c.dart';

// Resources
// https://www.renesas.com/en/document/dst/isl29125-datasheet
// https://github.com/sparkfun/SparkFun_ISL29125_Breakout_Arduino_Library

/// Default address of the [ISL29125] sensor.
const int isl29125DefaultI2Caddress = 0x44;

/// Device ID of the [ISL29125]
const int isl29125Id = 0x7D;

const int _regDeviceId = 0x00;
const int _regConfig1 = 0x01;
const int _regConfig2 = 0x02;
const int _regConfig3 = 0x03;
const int _regGreenLow = 0x09;

const int _resetCommand = 0x46;

/// CONFIG1: RGB sampling mode with 16 bit resolution
const int _modeRgb = 0x05;

/// CONFIG2: IR compensation on, maximum adjustment
const int _irAdjustHigh = 0xBF;

/// [ISL29125] measuring range
enum ISL29125range {
  /// 375 lux, for a dark environment
  lux375(0x00, 375),

  /// 10000 lux
  lux10000(0x08, 10000);

  final int value;

  /// Full scale in lux
  final int lux;
  const ISL29125range(this.value, this.lux);
}

/// [ISL29125] exception
class ISL29125exception implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  ISL29125exception(this.errorMsg);
}

/// [ISL29125] measured data: raw channel counts, color and illuminance.
class ISL29125result {
  /// Raw 16 bit count of the red channel
  final int rawRed;

  /// Raw 16 bit count of the green channel
  final int rawGreen;

  /// Raw 16 bit count of the blue channel
  final int rawBlue;

  /// Measuring range
  final ISL29125range range;

  ISL29125result(this.rawRed, this.rawGreen, this.rawBlue, this.range);

  /// Approximate illuminance in lux, derived from the green channel - its
  /// spectral response resembles the human eye.
  double get lux => rawGreen * range.lux / 65535.0;

  /// Is there enough light for a color? In complete darkness the color is
  /// black.
  bool get hasColor => max(rawRed, max(rawGreen, rawBlue)) > 0;

  int _colorByte(int raw) {
    // normalized against the brightest channel
    var brightest = max(rawRed, max(rawGreen, rawBlue));
    return brightest == 0 ? 0 : (255 * raw / brightest).round();
  }

  /// Red part of the color, 0-255
  int get red => _colorByte(rawRed);

  /// Green part of the color, 0-255
  int get green => _colorByte(rawGreen);

  /// Blue part of the color, 0-255
  int get blue => _colorByte(rawBlue);

  /// Color as a 24 bit RGB value: 0xRRGGBB
  int get rgb => red << 16 | green << 8 | blue;

  @override
  String toString() =>
      'ISL29125result [red=$red, green=$green, blue=$blue, lux=${lux.round()}, raw=($rawRed, $rawGreen, $rawBlue)]';

  /// Returns a [ISL29125result] as a JSON string.
  String toJSON() {
    return '{"lux":${lux.round()},"red":$red,"green":$green,"blue":$blue}';
  }
}

/// ISL29125 - RGB light sensor with IR blocking filter (SparkFun RGB Light
/// Sensor): color and approximate illuminance. The sensor has no clear
/// channel, so there is no color temperature like for the TCS34725.
///
/// See for more
/// * [ISL29125 example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_isl29125.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/isl29125.dart)
/// * [Datasheet](https://www.renesas.com/en/document/dst/isl29125-datasheet)
class ISL29125 {
  final I2C i2c;
  final int i2cAddress;
  ISL29125range _range;

  /// Creates a ISL29125 sensor instance that uses the [i2c] bus with
  /// the optional [i2cAddress] and measuring [range].
  ISL29125(this.i2c,
      [this.i2cAddress = isl29125DefaultI2Caddress,
      ISL29125range range = ISL29125range.lux10000])
      : _range = range {
    var id = i2c.readByteReg(i2cAddress, _regDeviceId);
    if (id != isl29125Id) {
      throw ISL29125exception(
          'Could not find sensor - wrong device ID 0x${id.toRadixString(16)}');
    }
    i2c.writeByteReg(i2cAddress, _regDeviceId, _resetCommand);
    sleep(const Duration(milliseconds: 100));
    i2c.writeByteReg(i2cAddress, _regConfig2, _irAdjustHigh);
    // no interrupts
    i2c.writeByteReg(i2cAddress, _regConfig3, 0x00);
    setRange(range);
  }

  /// Returns the measuring range.
  ISL29125range getRange() => _range;

  /// Sets the measuring [range] and waits 400 ms for the first complete
  /// RGB sampling cycle - one conversion takes about 100 ms per channel.
  void setRange(ISL29125range range) {
    i2c.writeByteReg(i2cAddress, _regConfig1, _modeRgb | range.value);
    _range = range;
    sleep(const Duration(milliseconds: 400));
  }

  /// Returns the latest measurement of the continuously measuring sensor.
  ISL29125result getValues() {
    // green, red, blue: 16 bit each, low byte first
    var data = i2c.readBytesReg(i2cAddress, _regGreenLow, 6);
    return ISL29125result(data[2] | data[3] << 8, data[0] | data[1] << 8,
        data[4] | data[5] << 8, _range);
  }
}

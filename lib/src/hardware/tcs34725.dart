// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:math';

import '../i2c.dart';

// Resources
// https://cdn-shop.adafruit.com/datasheets/TCS34725.pdf
// https://github.com/adafruit/Adafruit_CircuitPython_TCS34725
// ams design note DN40: Lux and CCT calculations using ams color sensors

/// Default address of the [TCS34725] sensor.
const int tcs34725DefaultI2Caddress = 0x29;

/// Command bit, must be set for every register access
const int _commandBit = 0x80;

/// Command type: auto-increment protocol for multi byte reads
const int _autoIncrement = 0x20;

const int _regEnable = 0x00;
const int _regAtime = 0x01;
const int _regControl = 0x0F;
const int _regId = 0x12;
const int _regStatus = 0x13;
const int _regCdataL = 0x14;

/// Enable register: power on
const int _enablePon = 0x01;

/// Enable register: RGBC ADC enable
const int _enableAen = 0x02;

/// Status register: RGBC data valid
const int _statusAvalid = 0x01;

/// Duration of one integration cycle in ms
const double _cycleMillis = 2.4;

// Coefficients of the ams design note DN40 for the TCS3472x
const double _deviceFactor = 310.0;
const double _rCoef = 0.136;
const double _gCoef = 1.0;
const double _bCoef = -0.444;
const double _ctCoef = 3810.0;
const double _ctOffset = 1391.0;

/// [TCS34725] gain of the RGBC ADC
enum TCS34725gain {
  gain1x(0x00, 1),
  gain4x(0x01, 4),
  gain16x(0x02, 16),
  gain60x(0x03, 60);

  /// Value of the control register
  final int value;

  /// Gain factor
  final int factor;
  const TCS34725gain(this.value, this.factor);
}

/// [TCS34725] integration time of the RGBC ADC
///
/// A longer integration time collects more light: higher resolution and
/// sensitivity, but a slower measurement.
enum TCS34725integrationTime {
  /// 1 cycle, max count 1024
  time2p4ms(0xFF),

  /// 10 cycles, max count 10240
  time24ms(0xF6),

  /// 21 cycles, max count 21504
  time50ms(0xEB),

  /// 42 cycles, max count 43008
  time101ms(0xD6),

  /// 64 cycles, max count 65535
  time154ms(0xC0),

  /// 256 cycles, max count 65535
  time614ms(0x00);

  /// Value of the ATIME register
  final int value;
  const TCS34725integrationTime(this.value);

  /// Number of 2.4 ms integration cycles
  int get cycles => 256 - value;

  /// Integration time in ms
  double get millis => cycles * _cycleMillis;

  /// Highest possible count of a channel
  int get maxCount => min(65535, cycles * 1024);
}

/// [TCS34725] exception
class TCS34725exception implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  TCS34725exception(this.errorMsg);
}

/// [TCS34725] measured data: raw channel counts, RGB color, color
/// temperature and illuminance.
class TCS34725result {
  /// Raw count of the red channel
  final int rawRed;

  /// Raw count of the green channel
  final int rawGreen;

  /// Raw count of the blue channel
  final int rawBlue;

  /// Raw count of the clear (unfiltered) channel
  final int rawClear;

  /// Integration time of the measurement
  final TCS34725integrationTime integrationTime;

  /// Gain of the measurement
  final TCS34725gain gain;

  /// Attenuation factor of a glass in front of the sensor: 1.0 for no
  /// glass, see [TCS34725.glassAttenuation].
  final double glassAttenuation;

  TCS34725result(this.rawRed, this.rawGreen, this.rawBlue, this.rawClear,
      this.integrationTime, this.gain,
      [this.glassAttenuation = 1.0]);

  /// Is the sensor saturated? The light is too bright for the current
  /// integration time and gain, [lux] and [colorTemperature] are null.
  bool get isSaturated {
    // Analog saturation for more than 63 cycles, digital saturation below.
    double saturation = integrationTime.maxCount.toDouble();
    // Ripple saturation: keep a 25% margin for short integration times.
    if (integrationTime.millis < 150) {
      saturation -= saturation / 4;
    }
    return rawClear >= saturation;
  }

  /// Infra red part of the light, calculated from the four channels.
  double get _ir {
    var sum = rawRed + rawGreen + rawBlue;
    return sum > rawClear ? (sum - rawClear) / 2.0 : 0.0;
  }

  /// Illuminance in lux, or null if the sensor is saturated.
  double? get lux {
    if (isSaturated) {
      return null;
    }
    var ir = _ir;
    var g1 = _rCoef * (rawRed - ir) +
        _gCoef * (rawGreen - ir) +
        _bCoef * (rawBlue - ir);
    var countsPerLux = (integrationTime.millis * gain.factor) /
        (glassAttenuation * _deviceFactor);
    return g1 / countsPerLux;
  }

  /// Color temperature in Kelvin, or null if the sensor is saturated or
  /// there is too little light for a calculation.
  double? get colorTemperature {
    if (isSaturated) {
      return null;
    }
    var ir = _ir;
    var r2 = rawRed - ir;
    if (r2 <= 0) {
      return null;
    }
    return _ctCoef * (rawBlue - ir) / r2 + _ctOffset;
  }

  int _colorByte(int raw) {
    if (rawClear == 0) {
      return 0;
    }
    // Normalize to the clear channel and apply a gamma of 2.5 for a color
    // which looks right on a display or a RGB LED.
    var normalized = (raw / rawClear * 256).truncate() / 255.0;
    var value = (pow(normalized, 2.5) * 255).truncate();
    return value > 255 ? 255 : value;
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
      'TCS34725result [red=$red, green=$green, blue=$blue, colorTemperature=${colorTemperature?.round()}, lux=${lux?.round()}, raw=($rawRed, $rawGreen, $rawBlue, $rawClear)]';

  /// Returns a [TCS34725result] as a JSON string. [fractionDigits] controls
  /// the number fraction digits of the color temperature and the lux value,
  /// both are `null` if the sensor is saturated.
  String toJSON([int fractionDigits = 0]) {
    var ct = colorTemperature;
    var l = lux;
    var ctText =
        ct == null ? 'null' : '"${ct.toStringAsFixed(fractionDigits)}"';
    var luxText = l == null ? 'null' : '"${l.toStringAsFixed(fractionDigits)}"';
    return '{"colorTemperature":$ctText,"lux":$luxText,"red":$red,"green":$green,"blue":$blue}';
  }
}

/// TCS34725 - RGB color sensor with a clear channel and IR blocking filter:
/// color, color temperature and illuminance.
///
/// See for more
/// * [TCS34725 example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_tcs34725.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/tcs34725.dart)
/// * [Datasheet](https://cdn-shop.adafruit.com/datasheets/TCS34725.pdf)
/// * This implementation is derived from project [Adafruit_CircuitPython_TCS34725](https://github.com/adafruit/Adafruit_CircuitPython_TCS34725)
class TCS34725 {
  final I2C i2c;
  final int i2cAddress;

  TCS34725integrationTime _integrationTime;
  TCS34725gain _gain;
  bool _active = false;

  /// The next measurement must wait for a complete integration cycle with
  /// the current configuration.
  bool _settle = true;

  /// Attenuation factor of a glass in front of the sensor, used for the lux
  /// calculation: 1.0 for no glass, e.g. 2.0 for a glass which lets pass
  /// 50% of the light.
  double glassAttenuation = 1.0;

  /// Creates a TCS34725 sensor instance that uses the [i2c] bus with
  /// the optional [i2cAddress], [integrationTime] and [gain].
  ///
  /// The defaults 154 ms / 4x fit to normal room light. The shortest
  /// integration time with gain 1x collects almost no light indoors.
  ///
  /// The sensor is switched on, see [setActive].
  TCS34725(this.i2c,
      [this.i2cAddress = tcs34725DefaultI2Caddress,
      TCS34725integrationTime integrationTime =
          TCS34725integrationTime.time154ms,
      TCS34725gain gain = TCS34725gain.gain4x])
      : _integrationTime = integrationTime,
        _gain = gain {
    var id = getId();
    // 0x44: TCS34721/TCS34725, 0x4D: TCS34723/TCS34727, 0x10: older revision
    if (id != 0x44 && id != 0x4D && id != 0x10) {
      throw TCS34725exception(
          'Could not find sensor - wrong chip ID 0x${id.toRadixString(16)}');
    }
    _writeReg(_regAtime, _integrationTime.value);
    _writeReg(_regControl, _gain.value);
    setActive(true);
  }

  int _readReg(int register) =>
      i2c.readByteReg(i2cAddress, _commandBit | register);

  void _writeReg(int register, int value) =>
      i2c.writeByteReg(i2cAddress, _commandBit | register, value);

  /// Returns the chip ID.
  int getId() => _readReg(_regId);

  /// Switches the sensor on or off. A switched off sensor is in a sleep
  /// state with a low power consumption.
  void setActive(bool active) {
    var enable = _readReg(_regEnable);
    if (active) {
      _writeReg(_regEnable, enable | _enablePon);
      // The oscillator needs 2.4 ms before the ADC can be enabled.
      sleep(const Duration(milliseconds: 3));
      _writeReg(_regEnable, enable | _enablePon | _enableAen);
      _settle = true;
    } else {
      _writeReg(_regEnable, enable & ~(_enablePon | _enableAen));
    }
    _active = active;
  }

  /// Is the sensor switched on?
  bool isActive() => _active;

  /// Returns the integration time.
  TCS34725integrationTime getIntegrationTime() => _integrationTime;

  /// Sets the [integrationTime]. The next [getValue] waits for a complete
  /// measurement with the new setting.
  void setIntegrationTime(TCS34725integrationTime integrationTime) {
    _writeReg(_regAtime, integrationTime.value);
    _integrationTime = integrationTime;
    _settle = true;
  }

  /// Returns the gain.
  TCS34725gain getGain() => _gain;

  /// Sets the [gain]. The next [getValue] waits for a complete measurement
  /// with the new setting.
  void setGain(TCS34725gain gain) {
    _writeReg(_regControl, gain.value);
    _gain = gain;
    _settle = true;
  }

  /// Has the sensor completed a measurement since it was switched on?
  bool isDataValid() => _readReg(_regStatus) & _statusAvalid != 0;

  /// Returns the latest measurement of the continuously measuring sensor.
  ///
  /// The first call after the sensor was switched on or its configuration
  /// was changed blocks for about two integration times, until a
  /// measurement with the current configuration is completed.
  TCS34725result getValue() {
    if (!_active) {
      throw TCS34725exception('Sensor is not active');
    }
    if (_settle) {
      // A cycle with the old configuration can be in progress: wait for
      // this cycle and a complete new one.
      sleep(Duration(
          microseconds: (2 * _integrationTime.millis * 1000).round() + 5000));
      var retry = 10;
      while (!isDataValid()) {
        if (--retry == 0) {
          throw TCS34725exception('Sensor provides no valid data');
        }
        sleep(const Duration(milliseconds: 10));
      }
      _settle = false;
    }
    // Clear, red, green and blue: 16 bit each, low byte first. Reading the
    // low byte latches the high byte.
    var data = i2c.readBytesReg(
        i2cAddress, _commandBit | _autoIncrement | _regCdataL, 8);
    if (data.length != 8) {
      throw TCS34725exception('Reading the color data failed');
    }
    int word(int index) => data[index] | data[index + 1] << 8;
    return TCS34725result(word(2), word(4), word(6), word(0), _integrationTime,
        _gain, glassAttenuation);
  }
}

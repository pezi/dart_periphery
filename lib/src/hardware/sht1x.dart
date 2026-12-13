// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import '../gpio.dart';

// Resources
// https://sensirion.com/media/documents/BD45ECB5/61642783/Sensirion_Humidity_Sensors_SHT1x_Datasheet.pdf

/// Temperature offset d1 in °C for a supply voltage of 3.3V.
const double sht1xD1at3p3V = -39.66;

/// Temperature offset d1 in °C for a supply voltage of 5V.
const double sht1xD1at5V = -40.1;

/// Command: measure temperature (14 bit)
const int _cmdTemperature = 0x03;

/// Command: measure humidity (12 bit)
const int _cmdHumidity = 0x05;

/// Command: soft reset
const int _cmdSoftReset = 0x1E;

/// A 14 bit measurement takes up to 320 ms.
const int _measureTimeoutMillis = 400;

// 14 bit temperature: T = d1 + d2 * raw
const double _d2 = 0.01;

// 12 bit humidity polynomial and temperature compensation
const double _c1 = -2.0468;
const double _c2 = 0.0367;
const double _c3 = -1.5955e-6;
const double _t1 = 0.01;
const double _t2 = 0.00008;

/// [SHT1x] exception
class SHT1xException implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  SHT1xException(this.errorMsg);
}

/// [SHT1x] measured data: temperature and humidity sensor.
class SHT1xResult {
  /// temperature °C
  final double temperature;

  /// relative humidity %
  final double humidity;

  SHT1xResult(this.temperature, this.humidity);

  @override
  String toString() =>
      'SHT1xResult [temperature=$temperature, humidity=$humidity]';

  /// Returns a [SHT1xResult] as a JSON string. [fractionDigits] controls
  /// the number fraction digits.
  String toJSON([int fractionDigits = 2]) {
    return '{"temperature":"${temperature.toStringAsFixed(fractionDigits)}","humidity":"${humidity.toStringAsFixed(fractionDigits)}"}';
  }
}

/// Sensirion SHT1x (SHT10, SHT11, SHT15) temperature and humidity sensor.
///
/// The chips differ only in their accuracy and speak the same proprietary
/// two-wire protocol with a clock line SCK and a bidirectional DATA line.
/// The protocol resembles I2C, but it is **not** I2C - the sensor can not be
/// connected to an I2C bus. The protocol is bit-banged on two GPIO lines.
///
/// The DATA line is driven in an open-drain style: released as input with
/// pull-up for a 1 and actively pulled low for a 0, because the sensor
/// drives the same line for its answer.
///
/// The sensor heats itself, if it measures more than 10% of the time: do
/// not call [getValue] more often than every two seconds.
///
/// The checksum of the sensor is not evaluated.
///
/// See for more
/// * [SHT1x example code](https://github.com/pezi/dart_periphery/blob/main/example/gpio_sht1x.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/sht1x.dart)
/// * [Datasheet](https://sensirion.com/media/documents/BD45ECB5/61642783/Sensirion_Humidity_Sensors_SHT1x_Datasheet.pdf)
class SHT1x {
  final GPIO _data;
  final GPIO _sck;
  bool _dataReleased = true;
  bool _disposed = false;

  /// Temperature offset in °C, depends on the supply voltage of the sensor:
  /// [sht1xD1at3p3V] or [sht1xD1at5V].
  double d1;

  /// Creates a SHT1x sensor instance with the lines [dataLine] and
  /// [sckLine] of the GPIO [chip].
  ///
  /// [bias] is the bias of the released DATA line. The internal pull-up
  /// is used by default, select [GPIObias.gpioBiasDefault] for a board with
  /// an external pull-up resistor or a GPIO chip without bias support.
  factory SHT1x(int dataLine, int sckLine,
      {int chip = 0,
      double d1 = sht1xD1at3p3V,
      GPIObias bias = GPIObias.gpioBiasPullUp}) {
    if (dataLine == sckLine) {
      throw SHT1xException('DATA and SCK line are the same');
    }
    var sck = GPIO(sckLine, GPIOdirection.gpioDirOutLow, chip);
    GPIO data;
    try {
      var config = GPIOconfig.defaultValues();
      config.direction = GPIOdirection.gpioDirIn;
      config.bias = bias;
      data = GPIO.advanced(dataLine, config, chip);
    } catch (_) {
      sck.dispose();
      rethrow;
    }
    var sensor = SHT1x._(data, sck, d1);
    try {
      // The sensor needs 11 ms after power-up before the first command.
      sleep(const Duration(milliseconds: 20));
      sensor._connectionReset();
    } catch (_) {
      sensor.dispose();
      rethrow;
    }
    return sensor;
  }

  SHT1x._(this._data, this._sck, this.d1);

  /// Converts a [raw] 14 bit temperature value to °C with the temperature
  /// offset [d1].
  static double convertTemperature(int raw, [double d1 = sht1xD1at3p3V]) {
    return d1 + _d2 * raw;
  }

  /// Converts a [raw] 12 bit humidity value to % relative humidity,
  /// compensated with the [temperature] in °C.
  static double convertHumidity(int raw, double temperature) {
    var linear = _c1 + _c2 * raw + _c3 * raw * raw;
    var compensated = (temperature - 25.0) * (_t1 + _t2 * raw) + linear;
    return compensated.clamp(0.0, 100.0).toDouble();
  }

  // ------------------------------------------------------------------
  // Line helpers: DATA is bidirectional and never driven high
  // ------------------------------------------------------------------

  /// Releases DATA: the pull-up makes it high, the sensor may drive it.
  void _dataRelease() {
    if (!_dataReleased) {
      _data.setGPIOdirection(GPIOdirection.gpioDirIn);
      _dataReleased = true;
    }
  }

  /// Actively pulls DATA low.
  void _dataLow() {
    if (_dataReleased) {
      _data.setGPIOdirection(GPIOdirection.gpioDirOutLow);
      _dataReleased = false;
    }
  }

  void _dataWrite(bool high) => high ? _dataRelease() : _dataLow();

  void _sckPulse() {
    _sck.write(true);
    _sck.write(false);
  }

  // ------------------------------------------------------------------
  // Protocol
  // ------------------------------------------------------------------

  /// Start pattern: DATA falls and rises while SCK is high.
  void _transmissionStart() {
    _dataRelease();
    _sck.write(false);
    _sck.write(true);
    _dataLow();
    _sck.write(false);
    _sck.write(true);
    _dataRelease();
    _sck.write(false);
  }

  /// Resynchronises the interface: DATA high and nine or more clocks.
  void _connectionReset() {
    _dataRelease();
    _sck.write(false);
    for (var i = 0; i < 10; ++i) {
      _sckPulse();
    }
  }

  /// Sends a command byte, returns false without the ACK of the sensor.
  bool _sendCommand(int command) {
    _transmissionStart();
    for (var bit = 7; bit >= 0; --bit) {
      _dataWrite(command & (1 << bit) != 0);
      _sckPulse();
    }
    // ACK: the sensor pulls DATA low during the ninth clock.
    _dataRelease();
    _sck.write(true);
    var acked = !_data.read();
    _sck.write(false);
    return acked;
  }

  /// Reads a byte. An [ack] keeps the transfer going, without it the
  /// sensor ends the transfer and skips its checksum byte.
  int _readByte(bool ack) {
    var value = 0;
    _dataRelease();
    for (var bit = 7; bit >= 0; --bit) {
      _sck.write(true);
      if (_data.read()) {
        value |= 1 << bit;
      }
      _sck.write(false);
    }
    _dataWrite(!ack);
    _sckPulse();
    _dataRelease();
    return value;
  }

  int _measure(int command, String name) {
    if (!_sendCommand(command)) {
      _connectionReset();
      throw SHT1xException(
          'Sensor does not acknowledge the $name command - check the wiring');
    }
    // The sensor releases DATA while measuring and pulls it low when done.
    var watch = Stopwatch()..start();
    while (_data.read()) {
      if (watch.elapsedMilliseconds > _measureTimeoutMillis) {
        _connectionReset();
        throw SHT1xException('Timeout of the $name measurement');
      }
      sleep(const Duration(milliseconds: 5));
    }
    var msb = _readByte(true);
    var lsb = _readByte(false);
    return msb << 8 | lsb;
  }

  void _checkStatus() {
    if (_disposed) {
      throw SHT1xException('SHT1x is already disposed');
    }
  }

  // ------------------------------------------------------------------
  // Public API
  // ------------------------------------------------------------------

  /// Returns the raw 14 bit temperature value. Blocks up to 320 ms.
  int getRawTemperature() {
    _checkStatus();
    return _measure(_cmdTemperature, 'temperature');
  }

  /// Returns the raw 12 bit humidity value. Blocks up to 80 ms.
  int getRawHumidity() {
    _checkStatus();
    return _measure(_cmdHumidity, 'humidity');
  }

  /// Returns the temperature in °C.
  double getTemperature() => convertTemperature(getRawTemperature(), d1);

  /// Measures temperature and humidity and returns a [SHT1xResult].
  /// Blocks up to 400 ms.
  SHT1xResult getValue() {
    var temperature = getTemperature();
    var humidity = convertHumidity(getRawHumidity(), temperature);
    return SHT1xResult(temperature, humidity);
  }

  /// Resets the interface and the status register of the sensor.
  void reset() {
    _checkStatus();
    _connectionReset();
    _sendCommand(_cmdSoftReset);
    // no command within 11 ms after a soft reset
    sleep(const Duration(milliseconds: 15));
  }

  /// Releases all internal native resources.
  void dispose() {
    _checkStatus();
    _disposed = true;
    try {
      _data.dispose();
    } finally {
      _sck.dispose();
    }
  }
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:math';

import '../i2c.dart';

// Resources
// https://www.sparkfun.com/datasheets/Components/General/BST-BMP085-DS000-05.pdf
// https://wiki.seeedstudio.com/Grove-Barometer_Sensor/

/// Fixed address of the [BMP085] sensor - there is no address pin.
const int bmp085DefaultI2Caddress = 0x77;

/// Chip ID of a BMP085 and a BMP180
const int bmp085Id = 0x55;

const int _regCalibration = 0xAA;
const int _regChipId = 0xD0;
const int _regControl = 0xF4;
const int _regData = 0xF6;

const int _cmdReadTemperature = 0x2E;
const int _cmdReadPressure = 0x34;

/// [BMP085] oversampling of the pressure measurement: a higher value
/// reduces the noise, but the measurement takes longer.
enum BMP085oversampling {
  /// 1 sample, 4.5 ms
  ultraLowPower(0, 5),

  /// 2 samples, 7.5 ms
  standard(1, 8),

  /// 4 samples, 13.5 ms
  highResolution(2, 14),

  /// 8 samples, 25.5 ms
  ultraHighResolution(3, 26);

  final int value;

  /// Conversion time in ms, rounded up
  final int conversionTime;
  const BMP085oversampling(this.value, this.conversionTime);
}

/// [BMP085] exception
class BMP085exception implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  BMP085exception(this.errorMsg);
}

/// The eleven factory constants stored in the EEPROM of a [BMP085].
class BMP085calibration {
  final int ac1, ac2, ac3, ac4, ac5, ac6, b1, b2, mb, mc, md;

  const BMP085calibration(this.ac1, this.ac2, this.ac3, this.ac4, this.ac5,
      this.ac6, this.b1, this.b2, this.mb, this.mc, this.md);

  /// Parses the 22 calibration bytes of the sensor.
  factory BMP085calibration.fromBytes(List<int> data) {
    if (data.length != 22) {
      throw BMP085exception(
          'Need 22 calibration bytes, got ${data.length} bytes');
    }
    // AC4, AC5 and AC6 are the only unsigned words.
    const signed = [
      true, true, true, false, false, false, //
      true, true, true, true, true
    ];
    var v = <int>[];
    for (var i = 0; i < 11; ++i) {
      var raw = data[i * 2] << 8 | data[i * 2 + 1];
      // No calibration word is ever 0x0000 or 0xFFFF according to the
      // datasheet - this is what a bus without a sensor reads back.
      if (raw == 0x0000 || raw == 0xFFFF) {
        throw BMP085exception(
            'Implausible calibration word $i = 0x${raw.toRadixString(16)} (bad I2C read?)');
      }
      v.add(signed[i] && raw > 0x7FFF ? raw - 0x10000 : raw);
    }
    return BMP085calibration(
        v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10]);
  }
}

/// [BMP085] measured data: temperature and pressure.
class BMP085result {
  /// temperature °C
  final double temperature;

  /// pressure in hPa
  final double pressure;

  BMP085result(this.temperature, this.pressure);

  /// Altitude in m above sea level according to the international
  /// barometric formula, for the given [seaLevelPressure] in hPa. The
  /// altitude moves with the weather as much as with the height.
  double getAltitude([double seaLevelPressure = 1013.25]) {
    return 44330.0 * (1.0 - pow(pressure / seaLevelPressure, 1.0 / 5.255));
  }

  @override
  String toString() =>
      'BMP085result [temperature=$temperature, pressure=$pressure]';

  /// Returns a [BMP085result] as a JSON string. [fractionDigits] controls
  /// the number fraction digits.
  String toJSON([int fractionDigits = 2]) {
    return '{"temperature":"${temperature.toStringAsFixed(fractionDigits)}","pressure":"${pressure.toStringAsFixed(fractionDigits)}","altitude":"${getAltitude().toStringAsFixed(fractionDigits)}"}';
  }
}

/// BMP085 / BMP180 barometer: temperature and pressure - the sensor of the
/// Grove Barometer Sensor and the ancestor of the BME280.
///
/// See for more
/// * [BMP085 example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_bmp085.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/bmp085.dart)
/// * [Datasheet](https://www.sparkfun.com/datasheets/Components/General/BST-BMP085-DS000-05.pdf)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-Barometer_Sensor/)
class BMP085 {
  final I2C i2c;
  final int i2cAddress;
  BMP085oversampling oversampling;
  late final BMP085calibration calibration;

  /// Creates a BMP085 sensor instance that uses the [i2c] bus with
  /// the optional [i2cAddress] and [oversampling].
  BMP085(this.i2c,
      [this.i2cAddress = bmp085DefaultI2Caddress,
      this.oversampling = BMP085oversampling.ultraHighResolution]) {
    var id = i2c.readByteReg(i2cAddress, _regChipId);
    if (id != bmp085Id) {
      throw BMP085exception(
          'Could not find sensor - wrong chip ID 0x${id.toRadixString(16)}');
    }
    calibration = BMP085calibration.fromBytes(
        i2c.readBytesReg(i2cAddress, _regCalibration, 22));
  }

  /// Converts the raw values of the sensor to temperature in °C and
  /// pressure in Pa - the integer algorithm of the BMP085 datasheet,
  /// section 3.5.
  static (double temperature, int pressure) compensate(
      BMP085calibration c, int rawTemperature, int rawPressure,
      [int oversampling = 0]) {
    // temperature
    var x1 = ((rawTemperature - c.ac6) * c.ac5) >> 15;
    // ~/ truncates toward zero like the division of the C reference code
    var x2 = (c.mc * 2048) ~/ (x1 + c.md);
    var b5 = x1 + x2;
    var temperature = ((b5 + 8) >> 4) / 10.0;

    // pressure
    var b6 = b5 - 4000;
    x1 = (c.b2 * ((b6 * b6) >> 12)) >> 11;
    x2 = (c.ac2 * b6) >> 11;
    var x3 = x1 + x2;
    var b3 = (((c.ac1 * 4 + x3) << oversampling) + 2) >> 2;
    x1 = (c.ac3 * b6) >> 13;
    x2 = (c.b1 * ((b6 * b6) >> 12)) >> 16;
    x3 = ((x1 + x2) + 2) >> 2;
    var b4 = (c.ac4 * (x3 + 32768)) >> 15;
    if (b4 == 0) {
      throw BMP085exception('Invalid calibration data');
    }
    var b7 = (rawPressure - b3) * (50000 >> oversampling);
    var pressure = b7 < 0x80000000 ? (b7 * 2) ~/ b4 : (b7 ~/ b4) * 2;
    x1 = (pressure >> 8) * (pressure >> 8);
    x1 = (x1 * 3038) >> 16;
    x2 = (-7357 * pressure) >> 16;
    pressure += (x1 + x2 + 3791) >> 4;
    return (temperature, pressure);
  }

  int _readRawTemperature() {
    i2c.writeByteReg(i2cAddress, _regControl, _cmdReadTemperature);
    sleep(const Duration(milliseconds: 5));
    var data = i2c.readBytesReg(i2cAddress, _regData, 2);
    return data[0] << 8 | data[1];
  }

  int _readRawPressure() {
    i2c.writeByteReg(
        i2cAddress, _regControl, _cmdReadPressure + (oversampling.value << 6));
    sleep(Duration(milliseconds: oversampling.conversionTime));
    var data = i2c.readBytesReg(i2cAddress, _regData, 3);
    return (data[0] << 16 | data[1] << 8 | data[2]) >> (8 - oversampling.value);
  }

  /// Returns a [BMP085result] with temperature and pressure.
  BMP085result getValues() {
    // The temperature is needed for the compensation of the pressure.
    var rawTemperature = _readRawTemperature();
    var rawPressure = _readRawPressure();
    var (temperature, pressure) = compensate(
        calibration, rawTemperature, rawPressure, oversampling.value);
    return BMP085result(temperature, pressure / 100.0);
  }
}

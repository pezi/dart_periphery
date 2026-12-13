// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import '../i2c.dart';

// Resources
// https://github.com/Apollon77/I2CSoilMoistureSensor
// https://github.com/ageir/chirp-rpi

/// Default address of the [Chirp] sensor.
const int chirpDefaultI2Caddress = 0x20;

const int _regGetCapacitance = 0x00;
const int _regMeasureLight = 0x03;
const int _regGetLight = 0x04;
const int _regGetTemperature = 0x05;
const int _regReset = 0x06;
const int _regGetVersion = 0x07;

/// A light measurement takes up to three seconds on the chip.
const Duration _lightMeasureTime = Duration(seconds: 3);

/// [Chirp] exception
class ChirpException implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  ChirpException(this.errorMsg);
}

/// [Chirp] measured data: soil moisture, temperature and light.
class ChirpResult {
  /// Raw capacitance, needed to calibrate [Chirp.capDry] and [Chirp.capWet]
  final int capacitance;

  /// Soil moisture 0 - 100 %, null without calibration
  final int? moisture;

  /// temperature °C
  final double temperature;

  /// Ambient light in raw brightness counts 0 - 65535, higher is brighter.
  /// null until the first light measurement is completed.
  final int? light;

  ChirpResult(this.capacitance, this.moisture, this.temperature, this.light);

  @override
  String toString() =>
      'ChirpResult [capacitance=$capacitance, moisture=$moisture, temperature=$temperature, light=$light]';

  /// Returns a [ChirpResult] as a JSON string.
  String toJSON() {
    return '{"moisture":$moisture,"temperature":"${temperature.toStringAsFixed(1)}","cap":$capacitance,"light":$light}';
  }
}

/// Catnip Electronics I2C Soil Moisture Sensor - the "Chirp" sensor: soil
/// moisture (capacitive), temperature and ambient light.
///
/// The moisture is reported as raw capacitance. For a percentage set the
/// calibration points [capDry] (sensor in the air) and [capWet] (sensor in
/// water).
///
/// See for more
/// * [Chirp example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_chirp.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/chirp.dart)
/// * Register protocol [I2CSoilMoistureSensor](https://github.com/Apollon77/I2CSoilMoistureSensor)
class Chirp {
  final I2C i2c;
  final int i2cAddress;

  /// Raw capacitance of the dry sensor
  int? capDry;

  /// Raw capacitance of the sensor in water
  int? capWet;

  int? _light;
  final Stopwatch _lightWatch = Stopwatch();

  /// Creates a Chirp sensor instance that uses the [i2c] bus with the
  /// optional [i2cAddress] and the calibration points [capDry] and
  /// [capWet]. The sensor is reset, which takes one second.
  Chirp(this.i2c,
      {this.i2cAddress = chirpDefaultI2Caddress, this.capDry, this.capWet}) {
    if (capDry != null && capDry == capWet) {
      throw ChirpException('capDry and capWet must differ');
    }
    reset();
  }

  int _readWord(int register) {
    var data = i2c.readBytesReg(i2cAddress, register, 2);
    return data[0] << 8 | data[1];
  }

  /// Resets the sensor. The sensor needs one second after a reset.
  void reset() {
    i2c.writeByte(i2cAddress, _regReset);
    sleep(const Duration(seconds: 1));
    _light = null;
    _lightWatch
      ..stop()
      ..reset();
  }

  /// Returns the firmware version.
  int getVersion() => _readWord(_regGetVersion) & 0xff;

  /// Returns the raw capacitance - higher is wetter.
  int getCapacitance() => _readWord(_regGetCapacitance);

  /// Maps a raw [capacitance] to a soil moisture 0 - 100 % between the
  /// calibration points [capDry] and [capWet].
  static int toPercent(int capacitance, int capDry, int capWet) {
    var percent = 100 * (capacitance - capDry) / (capWet - capDry);
    return percent.clamp(0, 100).round();
  }

  /// Returns the temperature in °C.
  double getTemperature() {
    var raw = _readWord(_regGetTemperature);
    if (raw >= 0x8000) {
      raw -= 0x10000;
    }
    return raw / 10.0;
  }

  /// Measures the ambient light in raw brightness counts 0 - 65535, higher
  /// is brighter. Blocks for three seconds.
  int measureLight() {
    i2c.writeByte(i2cAddress, _regMeasureLight);
    sleep(_lightMeasureTime);
    // the chip counts up in darkness
    return 65535 - _readWord(_regGetLight);
  }

  /// Harvests a finished light measurement and starts the next one - the
  /// measurement runs on the chip, this method never blocks.
  void _updateLight() {
    if (_lightWatch.isRunning && _lightWatch.elapsed >= _lightMeasureTime) {
      _light = 65535 - _readWord(_regGetLight);
      _lightWatch
        ..stop()
        ..reset();
    }
    if (!_lightWatch.isRunning) {
      i2c.writeByte(i2cAddress, _regMeasureLight);
      _lightWatch.start();
    }
  }

  /// Returns a [ChirpResult] without blocking.
  ///
  /// The light value is the result of a measurement started by an earlier
  /// call: it is null until the first measurement is completed, three
  /// seconds after the first call.
  ChirpResult getValues() {
    _updateLight();
    var capacitance = getCapacitance();
    var dry = capDry;
    var wet = capWet;
    return ChirpResult(
        capacitance,
        dry != null && wet != null && dry != wet
            ? toPercent(capacitance, dry, wet)
            : null,
        getTemperature(),
        _light);
  }
}

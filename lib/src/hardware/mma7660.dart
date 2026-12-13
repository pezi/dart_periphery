// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:math';

import '../i2c.dart';

// Resources
// https://www.nxp.com/docs/en/data-sheet/MMA7660FC.pdf
// https://wiki.seeedstudio.com/Grove-3-Axis_Digital_Accelerometer-1.5g/

/// Default address of the [MMA7660] sensor.
const int mma7660DefaultI2Caddress = 0x4C;

const int _regX = 0x00;
const int _regMode = 0x07;
const int _regSampleRate = 0x08;

/// A sample with this bit was updated during the read and is invalid.
const int _alertBit = 0x40;

/// Counts per g for the ±1.5 g range
const double _countsPerG = 21.33;

/// [MMA7660] sample rate in samples per second
enum MMA7660sampleRate {
  sps120(0x00),
  sps64(0x01),
  sps32(0x02),
  sps16(0x03),
  sps8(0x04),
  sps4(0x05),
  sps2(0x06),
  sps1(0x07);

  final int value;
  const MMA7660sampleRate(this.value);
}

/// [MMA7660] exception
class MMA7660exception implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  MMA7660exception(this.errorMsg);
}

/// [MMA7660] measured data: acceleration of the three axes in g.
class MMA7660result {
  final double x;
  final double y;
  final double z;

  MMA7660result(this.x, this.y, this.z);

  /// Creates a result from the raw 6 bit two's complement values.
  factory MMA7660result.fromRaw(int rawX, int rawY, int rawZ) {
    double g(int raw) {
      raw &= 0x3f;
      return (raw > 31 ? raw - 64 : raw) / _countsPerG;
    }

    return MMA7660result(g(rawX), g(rawY), g(rawZ));
  }

  /// Roll angle in degrees -180° to 180°
  double get roll => atan2(y, z) * 180.0 / pi;

  /// Pitch angle in degrees -90° to 90°
  double get pitch => atan2(-x, sqrt(y * y + z * z)) * 180.0 / pi;

  /// Total acceleration in g, 1.0 for a resting sensor
  double get gForce => sqrt(x * x + y * y + z * z);

  @override
  String toString() =>
      'MMA7660result [x=${x.toStringAsFixed(2)}, y=${y.toStringAsFixed(2)}, z=${z.toStringAsFixed(2)}]';

  /// Returns a [MMA7660result] as a JSON string: roll, pitch and g-force.
  String toJSON() {
    return '{"roll":"${roll.toStringAsFixed(1)}","pitch":"${pitch.toStringAsFixed(1)}","gforce":"${gForce.toStringAsFixed(2)}"}';
  }
}

/// MMA7660FC - 3-axis accelerometer ±1.5 g with 6 bit resolution, the
/// sensor of the Grove 3-Axis Digital Accelerometer ±1.5g.
///
/// See for more
/// * [MMA7660 example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_mma7660.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/mma7660.dart)
/// * [Datasheet](https://www.nxp.com/docs/en/data-sheet/MMA7660FC.pdf)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-3-Axis_Digital_Accelerometer-1.5g/)
class MMA7660 {
  final I2C i2c;
  final int i2cAddress;

  /// Creates a MMA7660 sensor instance that uses the [i2c] bus with
  /// the optional [i2cAddress] and [sampleRate].
  MMA7660(this.i2c,
      [this.i2cAddress = mma7660DefaultI2Caddress,
      MMA7660sampleRate sampleRate = MMA7660sampleRate.sps32]) {
    setSampleRate(sampleRate);
  }

  /// Sets the [sampleRate].
  void setSampleRate(MMA7660sampleRate sampleRate) {
    // The sensor can only be configured in the standby mode.
    setActive(false);
    i2c.writeByteReg(i2cAddress, _regSampleRate, sampleRate.value);
    setActive(true);
  }

  /// Switches between the active mode and the standby mode with a low
  /// power consumption.
  void setActive(bool active) {
    i2c.writeByteReg(i2cAddress, _regMode, active ? 0x01 : 0x00);
  }

  /// Returns the acceleration of the three axes.
  MMA7660result getValues() {
    for (var i = 0; i < 10; ++i) {
      var raw = i2c.readBytesReg(i2cAddress, _regX, 3);
      // read again, if a register was updated during the read
      if (raw.any((value) => value & _alertBit != 0)) {
        continue;
      }
      return MMA7660result.fromRaw(raw[0], raw[1], raw[2]);
    }
    throw MMA7660exception('Sensor kept reporting the alert bit');
  }
}

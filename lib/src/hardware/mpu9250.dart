// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:math';

import '../i2c.dart';
import 'bme280.dart';

// Resources
// https://invensense.tdk.com/wp-content/uploads/2015/02/PS-MPU-9250A-01-v1.1.pdf
// https://invensense.tdk.com/wp-content/uploads/2015/02/RM-MPU-9250A-00-v1.6.pdf
// https://wiki.seeedstudio.com/Grove-IMU_10DOF/

/// Default address of the [MPU9250] sensor.
const int mpu9250DefaultI2Caddress = 0x68;

/// Alternative address of the [MPU9250] sensor, pin AD0 high.
const int mpu9250AlternativeI2Caddress = 0x69;

/// Address of the AK8963 magnetometer inside of the [MPU9250].
const int ak8963I2Caddress = 0x0C;

// MPU9250 register
const int _regSmplrtDiv = 0x19;
const int _regConfig = 0x1A;
const int _regGyroConfig = 0x1B;
const int _regAccelConfig = 0x1C;
const int _regAccelConfig2 = 0x1D;
const int _regIntPinCfg = 0x37;
const int _regAccelXoutH = 0x3B;
const int _regUserCtrl = 0x6A;
const int _regPwrMgmt1 = 0x6B;
const int _regWhoAmI = 0x75;

/// INT_PIN_CFG: connect the auxiliary I2C bus with the magnetometer to the
/// host I2C bus
const int _bypassEnable = 0x02;

// AK8963 register
const int _akRegWia = 0x00;
const int _akRegSt1 = 0x02;
const int _akRegCntl1 = 0x0A;
const int _akRegAsax = 0x10;

const int _akDeviceId = 0x48;
const int _akModePowerDown = 0x00;
const int _akModeFuseRom = 0x0F;
const int _ak16Bit = 0x10;
const int _akSt1DataReady = 0x01;
const int _akSt2Overflow = 0x08;

/// 16 bit output: 4912 µT full scale for a raw value of 32760
const double _akMicroTeslaPerLsb = 4912.0 / 32760.0;

/// [MPU9250] full scale range of the accelerometer
enum MPU9250accelRange {
  g2(0x00, 2),
  g4(0x01, 4),
  g8(0x02, 8),
  g16(0x03, 16);

  final int value;

  /// Full scale in g
  final int g;
  const MPU9250accelRange(this.value, this.g);
}

/// [MPU9250] full scale range of the gyroscope
enum MPU9250gyroRange {
  dps250(0x00, 250),
  dps500(0x01, 500),
  dps1000(0x02, 1000),
  dps2000(0x03, 2000);

  final int value;

  /// Full scale in degrees per second
  final int dps;
  const MPU9250gyroRange(this.value, this.dps);
}

/// [MPU9250] measurement rate of the magnetometer
enum MPU9250magRate {
  hz8(0x02),
  hz100(0x06);

  final int value;
  const MPU9250magRate(this.value);
}

/// [MPU9250] exception
class MPU9250exception implements Exception {
  MPU9250exception(this.errorMsg);
  final String errorMsg;
  @override
  String toString() => errorMsg;
}

/// A vector with the three axes of a [MPU9250] measurement.
class MPU9250vector {
  final double x;
  final double y;
  final double z;
  const MPU9250vector(this.x, this.y, this.z);

  /// Length of the vector
  double get magnitude => sqrt(x * x + y * y + z * z);

  @override
  String toString() => '[x=${x.toStringAsFixed(3)}, y=${y.toStringAsFixed(3)}, '
      'z=${z.toStringAsFixed(3)}]';
}

/// [MPU9250] measured data: acceleration, angular speed, die temperature
/// and - if the magnetometer is available - the magnetic field.
class MPU9250result {
  /// Acceleration in g
  final MPU9250vector accel;

  /// Angular speed in degrees per second
  final MPU9250vector gyro;

  /// Magnetic field in µT in the axes of the magnetometer chip, null
  /// without a magnetometer or valid magnetometer data. See [MPU9250]
  /// for the orientation of the axes.
  final MPU9250vector? mag;

  /// Temperature of the chip in °C, some degrees above the ambient
  /// temperature
  final double temperature;

  MPU9250result(this.accel, this.gyro, this.mag, this.temperature);

  /// Roll angle in degrees -180° to 180°, calculated from the acceleration.
  double get roll => atan2(accel.y, accel.z) * 180.0 / pi;

  /// Pitch angle in degrees -90° to 90°, calculated from the acceleration.
  double get pitch =>
      atan2(-accel.x, sqrt(accel.y * accel.y + accel.z * accel.z)) * 180.0 / pi;

  /// Total acceleration in g, 1.0 for a resting sensor.
  double get gForce => accel.magnitude;

  /// Compass heading in degrees 0° to 360°, null without magnetometer data.
  ///
  /// The heading is calculated from the x and y axis of the magnetometer
  /// without tilt compensation: it is most accurate when the board lies
  /// flat. An uncalibrated magnetometer can be far off, see
  /// [MPU9250.magOffset].
  double? get heading {
    var m = mag;
    if (m == null) {
      return null;
    }
    var degrees = atan2(m.y, m.x) * 180.0 / pi;
    return degrees < 0 ? degrees + 360.0 : degrees;
  }

  @override
  String toString() =>
      'MPU9250result [accel=$accel, gyro=$gyro, mag=$mag, temperature=${temperature.toStringAsFixed(1)}]';

  /// Returns a [MPU9250result] as a JSON string: roll, pitch, heading
  /// (`null` without magnetometer data) and g-force.
  String toJSON([int fractionDigits = 1]) {
    var h = heading;
    return '{"roll":"${roll.toStringAsFixed(fractionDigits)}",'
        '"pitch":"${pitch.toStringAsFixed(fractionDigits)}",'
        '"heading":${h == null ? 'null' : '"${h.toStringAsFixed(fractionDigits)}"'},'
        '"gforce":"${gForce.toStringAsFixed(2)}"}';
  }
}

/// MPU-9250 / MPU-9255 nine-axis sensor: accelerometer, gyroscope and
/// AK8963 magnetometer.
///
/// The magnetometer is a separate chip inside of the package. It is
/// accessed directly with its own I2C address [ak8963I2Caddress] over the
/// bypass mode of the MPU-9250. A MPU-6500 (the same chip without the
/// magnetometer) is supported too, [hasMagnetometer] is false then.
///
/// **Axes**: The magnetic field is reported in the axes of the
/// magnetometer chip, which differ from the axes of the accelerometer and
/// gyroscope: magnetometer x = accelerometer y, magnetometer y =
/// accelerometer x, magnetometer z = - accelerometer z.
///
/// See for more
/// * [IMU 10DOF example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_imu10dof.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/mpu9250.dart)
/// * [Datasheet](https://invensense.tdk.com/wp-content/uploads/2015/02/PS-MPU-9250A-01-v1.1.pdf)
/// * [Register map](https://invensense.tdk.com/wp-content/uploads/2015/02/RM-MPU-9250A-00-v1.6.pdf)
class MPU9250 {
  final I2C i2c;
  final int i2cAddress;
  final MPU9250accelRange accelRange;
  final MPU9250gyroRange gyroRange;
  final MPU9250magRate magRate;

  int _whoAmI = 0;
  bool _hasMagnetometer = false;

  /// Factory sensitivity adjustment of the magnetometer axes
  final List<double> _magAdjust = [1.0, 1.0, 1.0];
  MPU9250vector? _lastMag;

  /// Hard iron offset of the magnetometer in µT for the axes x, y and z,
  /// subtracted from each measurement.
  ///
  /// To calibrate, turn the board around all axes, record the minimum and
  /// maximum of each axis and use (min + max) / 2 as offset.
  List<double> magOffset = [0.0, 0.0, 0.0];

  /// Creates a MPU9250 sensor instance that uses the [i2c] bus with
  /// the optional [i2cAddress], [accelRange], [gyroRange] and [magRate].
  MPU9250(this.i2c,
      {this.i2cAddress = mpu9250DefaultI2Caddress,
      this.accelRange = MPU9250accelRange.g8,
      this.gyroRange = MPU9250gyroRange.dps1000,
      this.magRate = MPU9250magRate.hz100}) {
    _whoAmI = i2c.readByteReg(i2cAddress, _regWhoAmI);
    // 0x71: MPU-9250, 0x73: MPU-9255, 0x70: MPU-6500 (no magnetometer)
    if (_whoAmI != 0x71 && _whoAmI != 0x73 && _whoAmI != 0x70) {
      throw MPU9250exception(
          'Could not find sensor - wrong chip ID 0x${_whoAmI.toRadixString(16)}');
    }
    _initMPU();
    if (_whoAmI != 0x70) {
      _initMagnetometer();
    }
  }

  void _initMPU() {
    // wake up and select the best available clock source
    i2c.writeByteReg(i2cAddress, _regPwrMgmt1, 0x00);
    sleep(const Duration(milliseconds: 100));
    i2c.writeByteReg(i2cAddress, _regPwrMgmt1, 0x01);
    sleep(const Duration(milliseconds: 100));
    // gyroscope low pass filter 41 Hz, sample rate 1 kHz / (1 + 4) = 200 Hz
    i2c.writeByteReg(i2cAddress, _regConfig, 0x03);
    i2c.writeByteReg(i2cAddress, _regSmplrtDiv, 0x04);
    i2c.writeByteReg(i2cAddress, _regGyroConfig, gyroRange.value << 3);
    i2c.writeByteReg(i2cAddress, _regAccelConfig, accelRange.value << 3);
    // accelerometer low pass filter 41 Hz
    i2c.writeByteReg(i2cAddress, _regAccelConfig2, 0x03);
    // I2C master off, bypass on: the magnetometer appears on the I2C bus
    i2c.writeByteReg(i2cAddress, _regUserCtrl, 0x00);
    i2c.writeByteReg(i2cAddress, _regIntPinCfg, _bypassEnable);
    sleep(const Duration(milliseconds: 10));
  }

  void _initMagnetometer() {
    var id = i2c.readByteReg(ak8963I2Caddress, _akRegWia);
    if (id != _akDeviceId) {
      throw MPU9250exception(
          'Could not find magnetometer - wrong chip ID 0x${id.toRadixString(16)}');
    }
    // read the factory sensitivity adjustment values from the fuse ROM
    i2c.writeByteReg(ak8963I2Caddress, _akRegCntl1, _akModePowerDown);
    sleep(const Duration(milliseconds: 10));
    i2c.writeByteReg(ak8963I2Caddress, _akRegCntl1, _akModeFuseRom);
    sleep(const Duration(milliseconds: 10));
    var asa = i2c.readBytesReg(ak8963I2Caddress, _akRegAsax, 3);
    for (var i = 0; i < 3; ++i) {
      _magAdjust[i] = (asa[i] - 128) / 256.0 + 1.0;
    }
    i2c.writeByteReg(ak8963I2Caddress, _akRegCntl1, _akModePowerDown);
    sleep(const Duration(milliseconds: 10));
    // continuous measurement with 16 bit output
    i2c.writeByteReg(ak8963I2Caddress, _akRegCntl1, _ak16Bit | magRate.value);
    sleep(const Duration(milliseconds: 10));
    _hasMagnetometer = true;
  }

  /// Returns the chip ID: 0x71 for a MPU-9250, 0x73 for a MPU-9255 and
  /// 0x70 for a MPU-6500.
  int getId() => _whoAmI;

  /// Is the magnetometer available?
  bool hasMagnetometer() => _hasMagnetometer;

  static int _int16(int high, int low) {
    var value = high << 8 | low;
    return value > 32767 ? value - 65536 : value;
  }

  /// Converts a [raw] die temperature value to °C.
  static double convertTemperature(int raw) => raw / 333.87 + 21.0;

  /// Returns the magnetic field in µT in the axes of the magnetometer chip,
  /// or null without a magnetometer.
  ///
  /// The magnetometer measures slower than the other sensors: without a new
  /// measurement the last one is returned. A magnetic overflow is dropped.
  MPU9250vector? getMagnetometer() {
    if (!_hasMagnetometer) {
      return null;
    }
    // ST1, 6 data bytes (low byte first) and ST2 - reading ST2 completes
    // the read and releases the data register for the next measurement.
    var data = i2c.readBytesReg(ak8963I2Caddress, _akRegSt1, 8);
    if (data[0] & _akSt1DataReady != 0 && data[7] & _akSt2Overflow == 0) {
      var raw = [
        _int16(data[2], data[1]),
        _int16(data[4], data[3]),
        _int16(data[6], data[5])
      ];
      _lastMag = MPU9250vector(
          raw[0] * _magAdjust[0] * _akMicroTeslaPerLsb - magOffset[0],
          raw[1] * _magAdjust[1] * _akMicroTeslaPerLsb - magOffset[1],
          raw[2] * _magAdjust[2] * _akMicroTeslaPerLsb - magOffset[2]);
    }
    return _lastMag;
  }

  /// Returns the measurement of all sensors.
  MPU9250result getValues() {
    // acceleration, temperature and gyroscope: 7 big endian words
    var data = i2c.readBytesReg(i2cAddress, _regAccelXoutH, 14);
    double accel(int index) =>
        _int16(data[index], data[index + 1]) * accelRange.g / 32768.0;
    double gyro(int index) =>
        _int16(data[index], data[index + 1]) * gyroRange.dps / 32768.0;
    return MPU9250result(
        MPU9250vector(accel(0), accel(2), accel(4)),
        MPU9250vector(gyro(8), gyro(10), gyro(12)),
        getMagnetometer(),
        convertTemperature(_int16(data[6], data[7])));
  }

  /// Puts the sensor and the magnetometer to sleep.
  void sleepMode() {
    if (_hasMagnetometer) {
      i2c.writeByteReg(ak8963I2Caddress, _akRegCntl1, _akModePowerDown);
    }
    i2c.writeByteReg(i2cAddress, _regPwrMgmt1, 0x40);
  }
}

/// [IMU10DOF] measured data: the [MPU9250result] of the motion sensor,
/// the ambient temperature and the barometric pressure.
class IMU10DOFresult {
  /// Acceleration, angular speed and magnetic field
  final MPU9250result motion;

  /// Ambient temperature in °C
  final double temperature;

  /// Barometric pressure in hPa
  final double pressure;

  IMU10DOFresult(this.motion, this.temperature, this.pressure);

  /// Roll angle in degrees
  double get roll => motion.roll;

  /// Pitch angle in degrees
  double get pitch => motion.pitch;

  /// Compass heading in degrees, see [MPU9250result.heading].
  double? get heading => motion.heading;

  /// Total acceleration in g
  double get gForce => motion.gForce;

  /// Altitude in m above sea level according to the international
  /// barometric formula, for the given [seaLevelPressure] in hPa.
  double getAltitude([double seaLevelPressure = 1013.25]) {
    return 44330.0 * (1.0 - pow(pressure / seaLevelPressure, 0.1903));
  }

  @override
  String toString() =>
      'IMU10DOFresult [temperature=${temperature.toStringAsFixed(1)}, pressure=${pressure.toStringAsFixed(2)}, roll=${roll.toStringAsFixed(1)}, pitch=${pitch.toStringAsFixed(1)}, heading=${heading?.toStringAsFixed(1)}, gForce=${gForce.toStringAsFixed(2)}]';

  /// Returns a [IMU10DOFresult] as a JSON string.
  String toJSON() {
    var h = heading;
    return '{"temperature":"${temperature.toStringAsFixed(1)}",'
        '"pressure":"${pressure.toStringAsFixed(2)}",'
        '"roll":"${roll.toStringAsFixed(1)}",'
        '"pitch":"${pitch.toStringAsFixed(1)}",'
        '"heading":${h == null ? 'null' : '"${h.toStringAsFixed(1)}"'},'
        '"gforce":"${gForce.toStringAsFixed(2)}"}';
  }
}

/// Grove IMU 10DOF v2.0: a [MPU9250] nine-axis motion sensor and a BMP280
/// barometer ([BME280] driver) on one board.
///
/// See for more
/// * [IMU 10DOF example code](https://github.com/pezi/dart_periphery/blob/main/example/i2c_imu10dof.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/mpu9250.dart)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-IMU_10DOF/)
class IMU10DOF {
  /// Motion sensor
  final MPU9250 mpu;

  /// Barometer
  final BME280 bmp;

  /// Creates an IMU 10DOF instance that uses the [i2c] bus with the
  /// optional addresses [mpuAddress] of the MPU-9250 and [bmpAddress] of
  /// the BMP280.
  IMU10DOF(I2C i2c,
      {int mpuAddress = mpu9250DefaultI2Caddress,
      int bmpAddress = bme280AlternativeI2Caddress})
      : mpu = MPU9250(i2c, i2cAddress: mpuAddress),
        bmp = BME280(i2c, bmpAddress);

  /// Returns the measurement of both sensors.
  IMU10DOFresult getValues() {
    var motion = mpu.getValues();
    var air = bmp.getValues();
    return IMU10DOFresult(motion, air.temperature, air.pressure);
  }
}

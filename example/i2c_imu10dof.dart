// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove IMU 10DOF v2.0 - MPU-9250 nine-axis motion sensor (accelerometer,
/// gyroscope, magnetometer) and BMP280 barometer
///
/// https://wiki.seeedstudio.com/Grove-IMU_10DOF/
///
/// For a MPU-9250 board without a barometer use the class MPU9250 directly:
///
///     var mpu = MPU9250(i2c);
///     var r = mpu.getValues();
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("IMU 10DOF sensor");

    var imu = IMU10DOF(i2c);
    print('MPU chip ID: 0x${imu.mpu.getId().toRadixString(16)}, '
        'magnetometer: ${imu.mpu.hasMagnetometer()}');
    print('Barometer: ${imu.bmp.getModel()}');

    // Optional: hard iron offset of the magnetometer in µT, see
    // MPU9250.magOffset for the calibration.
    // imu.mpu.magOffset = [12.0, -3.5, 20.1];

    while (true) {
      var r = imu.getValues();
      var heading = r.heading;
      print('Temperature [°C] : ${r.temperature.toStringAsFixed(1)}');
      print('Pressure [hPa]   : ${r.pressure.toStringAsFixed(2)}');
      print('Roll [°]         : ${r.roll.toStringAsFixed(1)}');
      print('Pitch [°]        : ${r.pitch.toStringAsFixed(1)}');
      print(
          'Heading [°]      : ${heading == null ? '-' : heading.toStringAsFixed(1)}');
      print('G-force [g]      : ${r.gForce.toStringAsFixed(2)}');
      print('Acceleration [g] : ${r.motion.accel}');
      print('Gyroscope [°/s]  : ${r.motion.gyro}');
      print('Magnetometer [µT]: ${r.motion.mag}');
      print(r.toJSON());
      print('');
      sleep(Duration(milliseconds: 250));
    }
  } finally {
    i2c.dispose();
  }
}

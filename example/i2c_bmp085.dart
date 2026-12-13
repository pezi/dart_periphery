// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// BMP085 / BMP180 barometer - temperature and pressure
///
/// https://wiki.seeedstudio.com/Grove-Barometer_Sensor/
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("BMP085 sensor");

    var s = BMP085(i2c);
    while (true) {
      var r = s.getValues();
      print("Temperature [°C]: ${r.temperature.toStringAsFixed(1)}");
      print("Pressure [hPa]  : ${r.pressure.toStringAsFixed(2)}");
      // relative to the standard sea level pressure of 1013.25 hPa
      print("Altitude [m]    : ${r.getAltitude().toStringAsFixed(1)}");
      print(r.toJSON());
      sleep(Duration(seconds: 2));
    }
  } finally {
    i2c.dispose();
  }
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Chirp - I2C soil moisture sensor: moisture, temperature and light
///
/// https://github.com/Apollon77/I2CSoilMoistureSensor
///
/// Calibration: note the printed capacitance of the sensor in the air
/// (capDry) and in a glass of water (capWet) and pass both values to the
/// constructor to get the moisture as a percentage.
const int? capDry = null; // e.g. 240
const int? capWet = null; // e.g. 550

void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("Chirp soil moisture sensor");

    // The constructor resets the sensor, this takes a second.
    var s = Chirp(i2c, capDry: capDry, capWet: capWet);
    print("Firmware version: 0x${s.getVersion().toRadixString(16)}");
    while (true) {
      // The light value is null for the first three seconds - the chip
      // needs this time for a light measurement.
      var r = s.getValues();
      print("Capacitance     : ${r.capacitance}");
      print("Moisture [%]    : ${r.moisture ?? "not calibrated"}");
      print("Temperature [°C]: ${r.temperature.toStringAsFixed(1)}");
      print("Light           : ${r.light ?? "-"}");
      print(r.toJSON());
      sleep(Duration(seconds: 2));
    }
  } finally {
    i2c.dispose();
  }
}

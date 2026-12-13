// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// TCS34725 - RGB color sensor: color, color temperature and illuminance
///
/// https://www.adafruit.com/product/1334
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("TCS34725 sensor");

    // Defaults: 154 ms integration time, 4x gain - fits to normal room light.
    // For a dark environment:
    // var s = TCS34725(i2c, tcs34725DefaultI2Caddress,
    //     TCS34725integrationTime.time614ms, TCS34725gain.gain60x);
    var s = TCS34725(i2c);
    print('Chip ID: 0x${s.getId().toRadixString(16)}');

    while (true) {
      var r = s.getValue();

      var color = r.rgb.toRadixString(16).padLeft(6, '0');
      print('Color : #$color (red ${r.red}, green ${r.green}, blue ${r.blue})');
      print('Raw   : red ${r.rawRed}, green ${r.rawGreen}, '
          'blue ${r.rawBlue}, clear ${r.rawClear}');
      if (r.isSaturated) {
        // too bright: reduce the gain or the integration time
        print('Sensor is saturated');
      } else {
        var ct = r.colorTemperature;
        print('Color temperature [K]: ${ct == null ? '-' : ct.round()}');
        print('Illuminance [lux]    : ${r.lux!.round()}');
      }
      print(r.toJSON());
      print('');
      sleep(Duration(milliseconds: 1000));
    }
  } finally {
    i2c.dispose();
  }
}

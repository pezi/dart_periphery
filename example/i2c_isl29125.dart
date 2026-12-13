// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// ISL29125 - RGB light sensor: color and approximate illuminance
///
/// https://www.sparkfun.com/sparkfun-rgb-light-sensor-isl29125.html
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("ISL29125 sensor");

    // For a dark environment:
    // var s = ISL29125(i2c, isl29125DefaultI2Caddress, ISL29125range.lux375);
    var s = ISL29125(i2c);
    while (true) {
      var r = s.getValues();
      if (r.hasColor) {
        var color = r.rgb.toRadixString(16).padLeft(6, "0");
        print(
            "Color : #$color (red ${r.red}, green ${r.green}, blue ${r.blue})");
      } else {
        print("Color : - (darkness)");
      }
      print("Raw   : red ${r.rawRed}, green ${r.rawGreen}, blue ${r.rawBlue}");
      print("Illuminance [lux]: ${r.lux.round()}");
      print(r.toJSON());
      sleep(Duration(seconds: 1));
    }
  } finally {
    i2c.dispose();
  }
}

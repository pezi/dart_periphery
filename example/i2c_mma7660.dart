// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// MMA7660FC - 3-axis accelerometer ±1.5 g
///
/// https://wiki.seeedstudio.com/Grove-3-Axis_Digital_Accelerometer-1.5g/
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("MMA7660 sensor");

    var s = MMA7660(i2c);
    sleep(Duration(milliseconds: 100));
    while (true) {
      var r = s.getValues();
      print("Acceleration [g]: $r");
      print("Roll [°]   : ${r.roll.toStringAsFixed(1)}");
      print("Pitch [°]  : ${r.pitch.toStringAsFixed(1)}");
      print("G-force [g]: ${r.gForce.toStringAsFixed(2)}");
      print(r.toJSON());
      sleep(Duration(milliseconds: 250));
    }
  } finally {
    i2c.dispose();
  }
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove Dust Sensor - Shinyei PPD42NS particle sensor
///
/// https://wiki.seeedstudio.com/Grove-Dust_Sensor/
///
/// Warning: The output of the sensor has a level of up to 4.5V, use a
/// voltage divider or a level shifter for a 3.3V GPIO.
///
/// Usage:
///   dart example/gpio_ppd42ns.dart              GPIO line 4
///   dart example/gpio_ppd42ns.dart 17           GPIO line 17

/// GPIO chip number /dev/gpiochip?
const int chip = 0;

/// Default line of the output pin, GPIO4 = pin 7 on a Raspberry Pi.
const int line = 4;

void main(List<String> args) {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  var gpioLine = args.isEmpty ? line : int.parse(args[0]);
  print('PPD42NS: GPIO line $gpioLine');
  var sensor = PPD42NS(gpioLine, chip: chip);
  try {
    print('A measurement takes ${sensor.window.inSeconds} seconds ...');
    while (true) {
      // Blocks until the measuring window is over. For a non-blocking
      // program call sensor.getValue() at least once per second, it
      // returns null during the first window.
      var dust = sensor.measure();
      print(
          'Low pulse occupancy [%]: ${sensor.getRatio()!.toStringAsFixed(2)}');
      print('{"dust": ${dust.toStringAsFixed(1)}}  pcs/0.01cf');
    }
  } finally {
    sensor.dispose();
  }
}

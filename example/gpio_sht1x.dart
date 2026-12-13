// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Sensirion SHT1x (SHT10, SHT11, SHT15) - temperature and humidity sensor
///
/// https://wiki.seeedstudio.com/Grove-Temperature_and_Humidity_Sensor-SHT11/
///
/// The sensor speaks a proprietary two-wire protocol, which is NOT I2C:
/// connect DATA and SCK to two GPIO lines, not to the I2C bus.
///
/// Usage:
///   dart example/gpio_sht1x.dart              DATA line 4, SCK line 5
///   dart example/gpio_sht1x.dart 23 24        DATA line 23, SCK line 24

/// GPIO chip number /dev/gpiochip?
const int chip = 0;

/// Default line of the DATA pin, GPIO4 = pin 7 on a Raspberry Pi.
const int dataLine = 4;

/// Default line of the SCK pin, GPIO5 = pin 29 on a Raspberry Pi.
const int sckLine = 5;

void main(List<String> args) {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  var data = args.isNotEmpty ? int.parse(args[0]) : dataLine;
  var sck = args.length >= 2 ? int.parse(args[1]) : sckLine;
  print('SHT1x: DATA line $data, SCK line $sck');

  // Sensor powered by 5V: SHT1x(data, sck, chip: chip, d1: sht1xD1at5V)
  var sensor = SHT1x(data, sck, chip: chip);
  try {
    while (true) {
      try {
        var r = sensor.getValue();
        print('SHT1x [t°] ${r.temperature.toStringAsFixed(2)}');
        print('SHT1x [%°] ${r.humidity.toStringAsFixed(2)}');
        print(r.toJSON());
      } on SHT1xException catch (e) {
        print('Read failed: $e');
      }
      // The sensor heats itself, if it is measured too often.
      sleep(Duration(seconds: 2));
    }
  } finally {
    sensor.dispose();
  }
}

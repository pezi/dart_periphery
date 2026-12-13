// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// DHT11 / DHT22 (AM2302) - temperature and humidity sensor
///
/// https://wiki.seeedstudio.com/Grove-TemperatureAndHumidity_Sensor/
/// https://wiki.seeedstudio.com/Grove-Temperature_and_Humidity_Sensor_Pro/
///
/// Usage:
///   dart example/gpio_dht.dart                 DHT11 on GPIO line 4
///   dart example/gpio_dht.dart dht22           DHT22 on GPIO line 4
///   dart example/gpio_dht.dart dht22 17        DHT22 on GPIO line 17

/// GPIO chip number /dev/gpiochip?
const int chip = 0;

/// Default line of the data pin, GPIO4 = pin 7 on a Raspberry Pi.
const int dataLine = 4;

void main(List<String> args) {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  var model = args.isEmpty ? DHTmodel.dht11 : DHTmodel.values.byName(args[0]);
  var line = args.length >= 2 ? int.parse(args[1]) : dataLine;
  print('${model.name.toUpperCase()}: GPIO line $line');

  var sensor = DHT(line, model, chip: chip);
  while (true) {
    try {
      // blocks up to some seconds: a failed read is repeated
      var r = sensor.getValue();
      print('DHT [t°] ${r.temperature.toStringAsFixed(1)}');
      print('DHT [%°] ${r.humidity.toStringAsFixed(1)}');
      print(r.toJSON());
    } on DHTexception catch (e) {
      // Single-wire reads fail now and then.
      print('Read failed: $e');
    }
    sleep(Duration(seconds: 2));
  }
}

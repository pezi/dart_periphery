// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'package:dart_periphery/dart_periphery.dart';

import 'parse_cmd_line.dart';

const wait = 2000;

/// Averaging window, a single ADC read of the probe is noisy.
const sampleCount = 4;

/// https://wiki.seeedstudio.com/Grove-Capacitive_Moisture_Sensor-Corrosion-Resistant/
///
/// Grove Capacitive Moisture Sensor - an analog probe, whose output voltage
/// falls as the soil gets wetter.
///
/// Calibration: note the printed ADC value of the dry sensor in the air
/// (adcDry) and of the sensor in a glass of water (adcWet) and pass both
/// values as parameter to get the moisture as a percentage.
///
/// Usage: [nano|grove|grovePlus] analogPin [adcDry adcWet]
void main(List<String> args) {
  if (args.length != 2 && args.length != 4) {
    print("Parameter: [nano|grove|grovePlus] analogPin [adcDry adcWet]");
    exit(0);
  }
  var tuple = checkArgs(true, args.sublist(0, 2), "analogPin");
  var pin = tuple.$2;
  var hat = tuple.$1;
  int? adcDry;
  int? adcWet;
  if (args.length == 4) {
    adcDry = int.parse(args[2]);
    adcWet = int.parse(args[3]);
    if (adcDry == adcWet) {
      print("adcDry and adcWet must differ!");
      exit(0);
    }
  }
  switch (hat) {
    case Hat.nano:
      var hat = NanoHatHub();
      print(hat.getFirmwareVersion());
      track(() => hat.analogRead(pin), 1023, adcDry, adcWet);
    case Hat.grovePlus:
      var hat = GrovePiPlusHat();
      print(hat.getFirmwareVersion());
      track(() => hat.analogRead(pin), 1023, adcDry, adcWet);
    case Hat.grove:
      var hat = GroveBaseHat();
      print(hat.getFirmware());
      print(hat.getName());
      track(() => hat.readADCraw(pin), 4095, adcDry, adcWet);
    case Hat.gpio:
      print("Not supported!");
  }
}

void track(int Function() read, int adcMax, int? adcDry, int? adcWet) {
  while (true) {
    var total = 0;
    for (var i = 0; i < sampleCount; ++i) {
      total += read();
      sleep(Duration(milliseconds: 2));
    }
    var adc = (total / sampleCount).round();
    if (adcDry != null && adcWet != null) {
      // The reading falls as the soil gets wetter.
      var percent = 100 * (adcDry - adc) / (adcDry - adcWet);
      print('{"moisture": ${percent.clamp(0, 100).round()}, '
          '"adc": $adc, "adcMax": $adcMax}');
    } else {
      print('{"adc": $adc, "adcMax": $adcMax}');
    }
    sleep(Duration(milliseconds: wait));
  }
}

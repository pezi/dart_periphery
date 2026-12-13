// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'package:dart_periphery/dart_periphery.dart';

import 'parse_cmd_line.dart';

/// Poll interval in ms
const wait = 40;

/// Mechanical travel of the knob in degrees, end to end.
const angleMax = 300.0;

/// How far the ADC count must move before a new value is printed, as a
/// fraction of the full scale. ADC noise jitters the reading by a few
/// counts with the knob at rest.
const deadbandRatio = 0.006;

/// https://wiki.seeedstudio.com/Grove-Rotary_Angle_Sensor/
///
/// Grove Rotary Angle Sensor - a 10 kOhm potentiometer with 300° of
/// mechanical travel, read by the ADC of an extension hat. The position is
/// printed whenever the knob is turned.
///
/// The resolution of the ADC depends on the hat: 12 bit (0 - 4095) for the
/// Grove Base Hat, 10 bit (0 - 1023) for the NanoHat Hub and the GrovePi+.
///
/// Usage: [nano|grove|grovePlus] analogPin
void main(List<String> args) {
  var tuple = checkArgs(true, args, "analogPin");
  var pin = tuple.$2;
  var hat = tuple.$1;
  switch (hat) {
    case Hat.nano:
      var hat = NanoHatHub();
      print(hat.getFirmwareVersion());
      track(() => hat.analogRead(pin), 1023);
    case Hat.grovePlus:
      var hat = GrovePiPlusHat();
      print(hat.getFirmwareVersion());
      track(() => hat.analogRead(pin), 1023);
    case Hat.grove:
      var hat = GroveBaseHat();
      print(hat.getFirmware());
      print(hat.getName());
      track(() => hat.readADCraw(pin), 4095);
    case Hat.gpio:
      print("Not supported!");
  }
}

/// Samples the knob and prints the position whenever it moved.
void track(int Function() read, int adcMax) {
  var deadband = (adcMax * deadbandRatio).round();
  int? printed;
  while (true) {
    // The Arduino based hats return -1 for a failed read.
    var adc = read().clamp(0, adcMax);
    var moved = printed == null || (adc - printed).abs() >= deadband;
    // Report the ends exactly, instead of stopping a deadband short of them.
    var atEnd = (adc == 0 || adc == adcMax) && adc != printed;
    if (moved || atEnd) {
      printed = adc;
      var angle = adc / adcMax * angleMax;
      print('{"adc": $adc, "adcMax": $adcMax, '
          '"angle": ${angle.toStringAsFixed(1)}, "angleMax": $angleMax}');
    }
    sleep(Duration(milliseconds: wait));
  }
}

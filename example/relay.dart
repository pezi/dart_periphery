// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove Relay modules with 1, 2 or 4 channels
///
/// https://wiki.seeedstudio.com/Grove-Relay/
/// https://wiki.seeedstudio.com/Grove-2-Channel_SPDT_Relay/
/// https://wiki.seeedstudio.com/Grove-4-Channel_SPDT_Relay/
///
/// Usage:
///   dart example/relay.dart gpio 5 6        relays on the GPIO lines 5 and 6
///   dart example/relay.dart nano 3 4        relays on D3, D4 of a NanoHat Hub
///   dart example/relay.dart grovePlus 3     relay on D3 of a GrovePi+
///   dart example/relay.dart i2c [bus]       4-channel I2C module, bus 1

/// GPIO chip number /dev/gpiochip?
const int chip = 0;

/// Set to true for a module, which switches on with a low level.
const bool activeLow = false;

void usage() {
  print('Parameter: gpio line1 [line2 ...] | nano pin1 [pin2 ...] | '
      'grovePlus pin1 [pin2 ...] | i2c [bus]');
  exit(0);
}

void main(List<String> args) {
  if (args.isEmpty) {
    usage();
  }
  List<int> pins = [];
  try {
    pins = [for (var arg in args.skip(1)) int.parse(arg)];
  } on FormatException {
    usage();
  }

  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  switch (args[0]) {
    case 'gpio':
      if (pins.isEmpty) {
        usage();
      }
      var relay = GPIOrelay(pins, activeLow: activeLow, chip: chip);
      try {
        demo(relay);
      } finally {
        relay.dispose();
      }
    case 'nano':
    case 'grovePlus':
      if (pins.isEmpty) {
        usage();
      }
      var hat = args[0] == 'nano' ? NanoHatHub() : GrovePiPlusHat();
      print('Firmware ${hat.getFirmwareVersion()}');
      demo(HatRelay(hat, pins, activeLow: activeLow));
    case 'i2c':
      // Select the right I2C bus number /dev/i2c-?
      // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian)
      var i2c = I2C(pins.isEmpty ? 1 : pins[0]);
      try {
        print('I2C info: ${i2c.getI2Cinfo()}');
        var relay = GroveI2Crelay(i2c);
        print('Firmware version: ${relay.getFirmwareVersion()}');
        demo(relay);
      } finally {
        i2c.dispose();
      }
    default:
      usage();
  }
}

void demo(Relay relay) {
  const pause = Duration(milliseconds: 500);
  print('Relay board with ${relay.channels} channel(s)');
  try {
    for (var channel = 0; channel < relay.channels; ++channel) {
      relay.set(channel, true);
      print(relay.toJSON());
      sleep(pause);
    }
    for (var channel = 0; channel < relay.channels; ++channel) {
      relay.toggle(channel);
      print(relay.toJSON());
      sleep(pause);
    }
    relay.setAll(true);
    print(relay.toJSON());
    sleep(pause);
  } finally {
    relay.setAll(false);
    print(relay.toJSON());
  }
}

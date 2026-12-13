// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove Ultrasonic Ranger / HC-SR04 - ultrasonic distance sensor
///
/// https://wiki.seeedstudio.com/Grove-Ultrasonic_Ranger/
///
/// Wiring of the Grove Ultrasonic Ranger (single SIG line):
///
/// | Board        | Grove        |
/// |--------------|--------------|
/// | 3.3V         | VCC (red)    |
/// | GND          | GND (black)  |
/// | GPIO [sigLine] | SIG (yellow) |
///
/// Usage:
///   dart example/gpio_ultrasonic.dart              Grove ranger, SIG on line 4
///   dart example/gpio_ultrasonic.dart 17           Grove ranger, SIG on line 17
///   dart example/gpio_ultrasonic.dart 23 24        HC-SR04, TRIG 23, ECHO 24
///
/// The distance is printed whenever it changes by at least [minDelta] mm,
/// the target enters or leaves the measuring range, or at least once per
/// second as a heartbeat.

/// GPIO chip number /dev/gpiochip?
/// 0 for Raspberry Pi (kernel 6.6.45 and newer also for the Raspberry Pi 5,
/// older kernels 4)
const int chip = 0;

/// Default line of the SIG pin, GPIO4 = pin 7 on a Raspberry Pi.
const int sigLine = 4;

/// Pause between two pings, the echo of the last ping must die down.
const Duration measureInterval = Duration(milliseconds: 100);

/// Print at least once within this period.
const Duration heartbeat = Duration(seconds: 1);

/// Smallest change in mm worth a print, a sonar reading jitters by a few mm.
const int minDelta = 5;

void main(List<String> args) {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  Ultrasonic sensor;
  if (args.length >= 2) {
    var trigger = int.parse(args[0]);
    var echo = int.parse(args[1]);
    print('HC-SR04: TRIG line $trigger, ECHO line $echo');
    sensor = Ultrasonic.hcsr04(trigger, echo, chip);
  } else {
    var line = args.isEmpty ? sigLine : int.parse(args[0]);
    print('Grove Ultrasonic Ranger: SIG line $line');
    sensor = Ultrasonic(line, chip);
  }

  // Optional: correct the speed of sound for the air temperature.
  // sensor.speedOfSound = Ultrasonic.speedOfSoundAt(25.0);

  // Stop with Ctrl-C.
  var running = true;
  ProcessSignal.sigint.watch().listen((_) => running = false);

  measure(sensor, () => running).whenComplete(() {
    sensor.dispose();
    exit(0);
  });
}

Future<void> measure(Ultrasonic sensor, bool Function() running) async {
  int? lastDistance;
  var everPrinted = false;
  var sinceLastPrint = Stopwatch()..start();

  while (running()) {
    // null: no echo or target out of range
    var distance = sensor.getDistance();

    var changed = !everPrinted ||
        (distance == null) != (lastDistance == null) ||
        (distance != null &&
            lastDistance != null &&
            (distance - lastDistance).abs() >= minDelta);

    if (changed || sinceLastPrint.elapsed >= heartbeat) {
      print(distance == null
          ? 'Distance: out of range'
          : 'Distance: $distance mm');
      everPrinted = true;
      lastDistance = distance;
      sinceLastPrint.reset();
    }
    // Give the event loop the chance to handle Ctrl-C.
    await Future.delayed(measureInterval);
  }
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove Speaker - a small amplified loudspeaker on a digital pin
///
/// https://wiki.seeedstudio.com/Grove-Speaker/
///
/// Usage:
///   dart example/gpio_speaker.dart              GPIO line 4, software square wave
///   dart example/gpio_speaker.dart 17           GPIO line 17, software square wave
///   dart example/gpio_speaker.dart pwm 0 0      hardware PWM chip 0, channel 0
///
/// A hardware PWM gives a clean tone. For a Raspberry Pi enable the PWM
/// with `dtoverlay=pwm` (GPIO18 = PWM channel 0) in /boot/firmware/config.txt
///
/// The software square wave works with any GPIO line, but it blocks a CPU
/// core while a tone is playing and the pitch can jitter.

/// GPIO chip number /dev/gpiochip?
const int chip = 0;

/// Default line of the SIG pin, GPIO4 = pin 7 on a Raspberry Pi.
const int sigLine = 4;

void main(List<String> args) {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  Speaker speaker;
  if (args.isNotEmpty && args[0] == 'pwm') {
    var pwmChip = args.length >= 2 ? int.parse(args[1]) : 0;
    var pwmChannel = args.length >= 3 ? int.parse(args[2]) : 0;
    print('Speaker: PWM chip $pwmChip, channel $pwmChannel');
    speaker = Speaker.pwm(pwmChip, pwmChannel);
  } else {
    var line = args.isEmpty ? sigLine : int.parse(args[0]);
    print('Speaker: GPIO line $line');
    speaker = Speaker(line, chip);
  }

  try {
    print('Tone: 440 Hz for 400 ms');
    speaker.playTone(440, Duration(milliseconds: 400));
    sleep(Duration(milliseconds: 300));

    print('Melody');
    speaker.playMelody();
    sleep(Duration(milliseconds: 300));

    print('Own melody with a pause');
    speaker.playMelody(const [
      SpeakerNote(523, Duration(milliseconds: 150)),
      SpeakerNote(0, Duration(milliseconds: 100)),
      SpeakerNote(523, Duration(milliseconds: 150)),
      SpeakerNote(784, Duration(milliseconds: 400)),
    ]);

    if (speaker.isPWM()) {
      // A hardware PWM tone sounds without blocking the program.
      print('Siren');
      for (var i = 0; i < 3; ++i) {
        for (var f = 600; f <= 1200; f += 20) {
          speaker.tone(f);
          sleep(Duration(milliseconds: 10));
        }
      }
      speaker.noTone();
    }
  } finally {
    speaker.dispose();
  }
}

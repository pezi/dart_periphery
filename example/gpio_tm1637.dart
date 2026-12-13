// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// TM1637 - Grove 4-Digit Display, a 7-segment display with a colon
///
/// https://wiki.seeedstudio.com/Grove-4-Digit_Display/
///
/// Wiring:
///
/// | Board           | Grove        |
/// |-----------------|--------------|
/// | 3.3V or 5V      | VCC (red)    |
/// | GND             | GND (black)  |
/// | GPIO [clkLine]  | CLK (yellow) |
/// | GPIO [dioLine]  | DIO (white)  |
///
/// Usage:
///   dart example/gpio_tm1637.dart                  CLK line 5, DIO line 4
///   dart example/gpio_tm1637.dart 23 24            CLK line 23, DIO line 24
///   dart example/gpio_tm1637.dart 23 24 7          ... with brightness 7
///
/// After a short demo the display works as a clock: it shows the local time
/// hh:mm with a blinking colon until Ctrl-C is pressed.

/// GPIO chip number /dev/gpiochip?
/// 0 for Raspberry Pi (kernel 6.6.45 and newer also for the Raspberry Pi 5,
/// older kernels 4)
const int chip = 0;

/// Default line of the CLK pin, GPIO5 = pin 29 on a Raspberry Pi.
const int clkLine = 5;

/// Default line of the DIO pin, GPIO4 = pin 7 on a Raspberry Pi.
const int dioLine = 4;

/// Colon blink half-period: on for 500 ms, off for 500 ms.
const Duration colonBlink = Duration(milliseconds: 500);

void main(List<String> args) async {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  var clk = args.isNotEmpty ? int.parse(args[0]) : clkLine;
  var dio = args.length >= 2 ? int.parse(args[1]) : dioLine;
  var brightness =
      args.length >= 3 ? int.parse(args[2]) : tm1637DefaultBrightness;

  print('TM1637: CLK line $clk, DIO line $dio, brightness $brightness');
  var display = TM1637(clk, dio, chip);
  try {
    display.setBrightness(brightness);

    // Placeholder, like a clock without a time.
    display.showText('--:--');
    await Future.delayed(const Duration(seconds: 1));

    print('Count down');
    for (var i = 10; i >= -3; --i) {
      display.showNumber(i);
      await Future.delayed(const Duration(milliseconds: 200));
    }

    print('Brightness 0-$tm1637MaxBrightness');
    display.showText('8888');
    for (var b = 0; b <= tm1637MaxBrightness; ++b) {
      display.setBrightness(b);
      await Future.delayed(const Duration(milliseconds: 200));
    }
    display.setBrightness(brightness);

    print('Text');
    for (var text in ['HELO', 'dArt', '21°C']) {
      display.showText(text);
      await Future.delayed(const Duration(seconds: 1));
    }

    print('Clock - stop with Ctrl-C');
    await clock(display);
  } finally {
    display.clear();
    display.dispose();
  }
  exit(0);
}

/// Shows the local time with a blinking colon until Ctrl-C is pressed.
Future<void> clock(TM1637 display) async {
  var stop = Completer<void>();
  var sigint = ProcessSignal.sigint.watch().listen((_) {
    if (!stop.isCompleted) {
      stop.complete();
    }
  });

  var colon = true;
  var lastMinute = -1;
  void render() {
    var now = DateTime.now();
    display.showTime(now.hour, now.minute, colon);
    if (now.minute != lastMinute) {
      lastMinute = now.minute;
      print('Time: ${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}');
    }
    colon = !colon;
  }

  render();
  var timer = Timer.periodic(colonBlink, (_) => render());
  await stop.future;
  timer.cancel();
  await sigint.cancel();
}

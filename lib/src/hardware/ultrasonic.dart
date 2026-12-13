// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import '../gpio.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-Ultrasonic_Ranger/
// https://cdn.sparkfun.com/datasheets/Sensors/Proximity/HCSR04.pdf

/// Default speed of sound in m/s (dry air, 20 °C).
const double ultrasonicDefaultSpeedOfSound = 343.0;

/// Default lower limit of the measuring range in mm.
const int ultrasonicDefaultMinRange = 20;

/// Default upper limit of the measuring range in mm
/// (Grove Ultrasonic Ranger: 3.5 m, HC-SR04: 4 m).
const int ultrasonicDefaultMaxRange = 3500;

/// Default time in ms to wait for the complete echo pulse.
///
/// The echo of a 3.5 m target takes about 20 ms, but a module without an
/// echo keeps its pulse high for up to 38 ms.
const int ultrasonicDefaultEchoTimeout = 60;

/// [Ultrasonic] exception
class UltrasonicException implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  UltrasonicException(this.errorMsg);
}

/// Ultrasonic distance sensor (40 kHz sonar) like the
/// Grove Ultrasonic Ranger or the HC-SR04.
///
/// One measurement: the trigger line is driven with a short high pulse, the
/// module sends a sonar burst and answers with an echo pulse. The width of
/// this pulse is the time the sound needs to the target and back.
///
/// The echo pulse is timed with the edge event timestamps of the Linux
/// kernel ([GPIO.readEvent]), not by a polling loop in Dart. This keeps the
/// result independent of the scheduling jitter of the Dart process - one
/// millisecond of pulse error would be 17 cm of distance error. Therefore a
/// character device GPIO is needed, sysfs GPIOs are not supported.
///
/// * [Ultrasonic] - Grove Ultrasonic Ranger, a single SIG line for trigger
///   and echo
/// * [Ultrasonic.hcsr04] - HC-SR04 and compatible modules with separate
///   TRIG and ECHO lines
///
/// The measurement blocks up to [echoTimeout] ms. Pause about 60 - 100 ms
/// between two measurements to let the echo die down.
///
/// **Warning**: The ECHO line of a HC-SR04 powered by 5V has a 5V level, a
/// voltage divider or a level shifter is needed for the 3.3V GPIOs of most
/// boards.
///
/// See for more
/// * [Ultrasonic example code](https://github.com/pezi/dart_periphery/blob/main/example/gpio_ultrasonic.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/ultrasonic.dart)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-Ultrasonic_Ranger/)
/// * [HC-SR04 datasheet](https://cdn.sparkfun.com/datasheets/Sensors/Proximity/HCSR04.pdf)
class Ultrasonic {
  /// Trigger line, for the single line variant also the echo line.
  final GPIO _trigger;

  /// Echo line, null for the single line variant.
  final GPIO? _echo;

  /// Speed of sound in m/s used to convert the echo time to a distance.
  ///
  /// The speed depends on the air temperature, see
  /// [speedOfSoundAt].
  double speedOfSound = ultrasonicDefaultSpeedOfSound;

  /// Lower limit of the measuring range in mm, a shorter distance is
  /// reported as out of range.
  int minRange = ultrasonicDefaultMinRange;

  /// Upper limit of the measuring range in mm, a longer distance is
  /// reported as out of range.
  int maxRange = ultrasonicDefaultMaxRange;

  /// Time in ms to wait for the complete echo pulse.
  int echoTimeout = ultrasonicDefaultEchoTimeout;

  /// Width of the trigger pulse in µs. The modules need at least 10 µs, a
  /// longer pulse is tolerated.
  int triggerPulseWidth = 10;

  bool _disposed = false;

  /// Creates a Grove Ultrasonic Ranger instance with the single SIG [line]
  /// of the GPIO [chip], used for both trigger and echo.
  Ultrasonic(int line, [int chip = 0])
      : _trigger = GPIO(line, GPIOdirection.gpioDirOutLow, chip),
        _echo = null;

  /// Creates a HC-SR04 instance with the separate lines [triggerLine] and
  /// [echoLine] of the GPIO [chip].
  factory Ultrasonic.hcsr04(int triggerLine, int echoLine, [int chip = 0]) {
    if (triggerLine == echoLine) {
      throw UltrasonicException(
          'Trigger and echo line are the same, use Ultrasonic(line)');
    }
    var trigger = GPIO(triggerLine, GPIOdirection.gpioDirOutLow, chip);
    try {
      var echo = GPIO(echoLine, GPIOdirection.gpioDirIn, chip);
      try {
        echo.setGPIOedge(GPIOedge.gpioEdgeBoth);
      } catch (_) {
        echo.dispose();
        rethrow;
      }
      return Ultrasonic._(trigger, echo);
    } catch (_) {
      trigger.dispose();
      rethrow;
    }
  }

  Ultrasonic._(this._trigger, this._echo);

  /// Returns the speed of sound in m/s for dry air with the temperature
  /// [celsius], a value for [speedOfSound].
  static double speedOfSoundAt(double celsius) => 331.3 + 0.606 * celsius;

  /// Returns true for the variant with a single line for trigger and echo.
  bool isSingleLine() => _echo == null;

  void _checkStatus() {
    if (_disposed) {
      throw UltrasonicException('Ultrasonic sensor is already disposed');
    }
  }

  /// Sends one ping and returns the width of the echo pulse in nano seconds,
  /// or null if no complete echo pulse arrived within [echoTimeout].
  int? getEchoTime() {
    _checkStatus();
    var echo = _echo;
    if (echo == null) {
      return _pingSingleLine();
    }

    // Drop edges left over from an earlier measurement which timed out.
    while (echo.poll(0) == GPIOpolling.success) {
      echo.readEvent();
    }
    _sendTrigger();
    return _timeEchoPulse(echo);
  }

  /// Sends one ping and returns the distance in mm, or null if there is no
  /// echo or the target is out of the range [minRange] - [maxRange].
  int? getDistance() {
    var nanos = getEchoTime();
    if (nanos == null) {
      return null;
    }
    var mm = echoTimeToDistance(nanos, speedOfSound).round();
    if (mm < minRange || mm > maxRange) {
      return null;
    }
    return mm;
  }

  /// Converts the width of an echo pulse in [nanoSeconds] to a distance in
  /// mm. The pulse covers the distance twice.
  static double echoTimeToDistance(int nanoSeconds,
      [double speedOfSound = ultrasonicDefaultSpeedOfSound]) {
    // m/s = mm/ms = 1e-6 mm/ns
    return nanoSeconds * speedOfSound * 1e-6 / 2.0;
  }

  void _sendTrigger() {
    _trigger.write(false);
    sleep(const Duration(microseconds: 2));
    _trigger.write(true);
    sleep(Duration(microseconds: triggerPulseWidth));
    _trigger.write(false);
  }

  int? _pingSingleLine() {
    var sig = _trigger;
    // The preceding measurement left the line as input.
    sig.setGPIOdirection(GPIOdirection.gpioDirOutLow);
    _sendTrigger();
    // Hand the line over to the module. It starts the echo pulse only after
    // its sonar burst, this leaves time to enable the edge detection.
    sig.setGPIOdirection(GPIOdirection.gpioDirIn);
    sig.setGPIOedge(GPIOedge.gpioEdgeBoth);
    return _timeEchoPulse(sig);
  }

  /// Waits for the rising and the falling edge of the echo pulse.
  int? _timeEchoPulse(GPIO echo) {
    var watch = Stopwatch()..start();
    int? rise;
    while (true) {
      var remaining = echoTimeout * 1000 - watch.elapsedMicroseconds;
      if (remaining <= 0) {
        return null;
      }
      if (echo.poll((remaining + 999) ~/ 1000) == GPIOpolling.timeout) {
        return null;
      }
      var event = echo.readEvent();
      if (event.edge == GPIOedge.gpioEdgeRising) {
        rise = event.nanoSeconds;
      } else if (event.edge == GPIOedge.gpioEdgeFalling) {
        if (rise == null) {
          // The start of the pulse was missed, the pulse can not be timed.
          return null;
        }
        return event.nanoSeconds - rise;
      }
    }
  }

  /// Releases all internal native resources.
  void dispose() {
    _checkStatus();
    _disposed = true;
    try {
      _trigger.dispose();
    } finally {
      _echo?.dispose();
    }
  }
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../gpio.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-Dust_Sensor/
// https://www.howmuchsnow.com/arduino/airquality/grovedust/

/// Default measuring window of the [PPD42NS]
const Duration ppd42nsDefaultWindow = Duration(seconds: 30);

/// Grove Dust Sensor - Shinyei PPD42NS particle sensor.
///
/// The sensor pulls its output low while particles scatter light inside of
/// its chamber. The low pulse occupancy (LPO) - the part of the time the
/// output is low - is accumulated over a [window] of 30 seconds and
/// converted to a particle concentration in pcs/0.01cf.
///
/// The 10 - 90 ms pulses are timed with the edge event timestamps of the
/// Linux kernel ([GPIO.readEvent]). A character device GPIO is needed,
/// sysfs GPIOs are not supported.
///
/// The kernel queues only a few edge events: call [update] or [getValue]
/// at least once per second, or use the blocking [measure].
///
/// **Warning**: The sensor is powered by 5V and its output has a level of
/// up to 4.5V - a voltage divider or a level shifter is needed for the
/// 3.3V GPIOs of most boards.
///
/// See for more
/// * [PPD42NS example code](https://github.com/pezi/dart_periphery/blob/main/example/gpio_ppd42ns.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/ppd42ns.dart)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-Dust_Sensor/)
class PPD42NS {
  final GPIO _gpio;

  /// Measuring window
  Duration window;

  final Stopwatch _watch = Stopwatch();

  /// Accumulated low time of the completed pulses in this window in µs
  int _lowMicros = 0;

  /// Kernel timestamp in ns of the falling edge of the pulse in progress
  int? _fallNs;

  /// Stopwatch time in µs, when the pulse in progress was noticed
  int? _lowSinceMicros;

  double? _ratio;
  bool _disposed = false;

  /// Creates a PPD42NS sensor instance on the GPIO [line] of the GPIO
  /// [chip] with the measuring [window].
  PPD42NS(int line, {int chip = 0, this.window = ppd42nsDefaultWindow})
      : _gpio = GPIO(line, GPIOdirection.gpioDirIn, chip) {
    try {
      _gpio.setGPIOedge(GPIOedge.gpioEdgeBoth);
      _watch.start();
      // A line which is already low gets no falling edge: treat it as a
      // pulse in progress, so a stuck line reports a huge value and not
      // perfectly clean air.
      if (!_gpio.read()) {
        _lowSinceMicros = 0;
      }
    } catch (_) {
      _gpio.dispose();
      rethrow;
    }
  }

  /// Converts the low pulse occupancy [ratio] in percent to a particle
  /// concentration in pcs/0.01cf (particles > 1 µm per 283 ml) with the
  /// characteristic curve of the sensor.
  static double ratioToConcentration(double ratio) {
    return 1.1 * ratio * ratio * ratio -
        3.8 * ratio * ratio +
        520.0 * ratio +
        0.62;
  }

  void _checkStatus() {
    if (_disposed) {
      throw StateError('PPD42NS is already disposed');
    }
  }

  void _handleEvent(GPIOreadEvent event) {
    if (event.edge == GPIOedge.gpioEdgeFalling) {
      _fallNs = event.nanoSeconds;
      _lowSinceMicros ??= _watch.elapsedMicroseconds;
    } else if (event.edge == GPIOedge.gpioEdgeRising) {
      var fall = _fallNs;
      var since = _lowSinceMicros;
      if (fall != null && since != null && since > 0) {
        // exact pulse width from the kernel timestamps
        _lowMicros += (event.nanoSeconds - fall) ~/ 1000;
      } else if (since != null) {
        // pulse started before this window or before the line was opened
        _lowMicros += _watch.elapsedMicroseconds - since;
      }
      _fallNs = null;
      _lowSinceMicros = null;
    }
  }

  void _closeWindow() {
    var elapsed = _watch.elapsedMicroseconds;
    var low = _lowMicros;
    var since = _lowSinceMicros;
    if (since != null) {
      // A pulse spans the end of the window: credit the elapsed part to
      // this window, the rest to the next one.
      low += elapsed - since;
      _lowSinceMicros = 0;
      _fallNs = null;
    }
    _ratio = (low / elapsed * 100.0).clamp(0.0, 100.0).toDouble();
    _lowMicros = 0;
    _watch.reset();
  }

  /// Processes the edge events queued by the kernel and closes the
  /// measuring window, if it is over. Does not block.
  void update() {
    _checkStatus();
    while (_gpio.poll(0) == GPIOpolling.success) {
      _handleEvent(_gpio.readEvent());
    }
    if (_watch.elapsed >= window) {
      _closeWindow();
    }
  }

  /// Returns the low pulse occupancy of the last completed window in
  /// percent, or null during the first window.
  double? getRatio() {
    update();
    return _ratio;
  }

  /// Returns the particle concentration of the last completed window in
  /// pcs/0.01cf, or null during the first window. Does not block.
  double? getValue() {
    var ratio = getRatio();
    return ratio == null ? null : ratioToConcentration(ratio);
  }

  /// Blocks until the current measuring window is over and returns its
  /// particle concentration in pcs/0.01cf.
  double measure() {
    _checkStatus();
    while (true) {
      var remaining = (window - _watch.elapsed).inMilliseconds;
      if (remaining <= 0) {
        break;
      }
      if (_gpio.poll(remaining > 200 ? 200 : remaining) ==
          GPIOpolling.success) {
        _handleEvent(_gpio.readEvent());
      }
    }
    update();
    return ratioToConcentration(_ratio!);
  }

  /// Releases all internal native resources.
  void dispose() {
    _checkStatus();
    _disposed = true;
    _gpio.dispose();
  }
}

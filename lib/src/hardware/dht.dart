// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import '../gpio.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-TemperatureAndHumidity_Sensor/
// https://www.sparkfun.com/datasheets/Sensors/Temperature/DHT22.pdf

/// A bit with a distance of more than this value in ns between two falling
/// edges is a 1: a 0 takes about 78 µs, a 1 about 120 µs.
const int _bitThresholdNs = 100000;

/// Falling edges of a complete answer: the response pulse and 40 bits
const int _edgeCount = 42;

/// [DHT] sensor model
enum DHTmodel {
  /// DHT11 - blue housing, 1 °C / 1 % resolution, 0 - 50 °C.
  /// The top bit of the humidity is always 0.
  dht11(1, Duration(seconds: 1)),

  /// DHT22 / AM2302 - white housing, 0.1 °C / 0.1 % resolution,
  /// -40 - 80 °C. The top 6 bits of the humidity are always 0.
  dht22(6, Duration(seconds: 2));

  /// Number of leading bits, which are always 0 for a valid humidity.
  final int leadingZeroBits;

  /// Minimal pause between two measurements
  final Duration minInterval;
  const DHTmodel(this.leadingZeroBits, this.minInterval);
}

/// [DHT] exception
class DHTexception implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  DHTexception(this.errorMsg);
}

/// [DHT] measured data: temperature and humidity sensor.
class DHTresult {
  /// temperature °C
  final double temperature;

  /// relative humidity %
  final double humidity;

  DHTresult(this.temperature, this.humidity);

  @override
  String toString() =>
      'DHTresult [temperature=$temperature, humidity=$humidity]';

  /// Returns a [DHTresult] as a JSON string. [fractionDigits] controls the
  /// number fraction digits.
  String toJSON([int fractionDigits = 1]) {
    return '{"temperature":"${temperature.toStringAsFixed(fractionDigits)}","humidity":"${humidity.toStringAsFixed(fractionDigits)}"}';
  }
}

/// DHT11 / DHT22 (AM2302) temperature and humidity sensor with a
/// single-wire protocol - the Grove Temperature & Humidity Sensor (Pro).
///
/// The sensor answers a start signal with 40 bits, encoded in the length of
/// pulses of 26 - 70 µs. A Dart loop can not sample such pulses, therefore
/// the bits are decoded from the timestamps of the falling edges, which are
/// recorded by the Linux kernel ([GPIO.readEvent]). A character device GPIO
/// is needed, sysfs GPIOs are not supported.
///
/// **Limitation**: After the start signal the line must be switched from
/// output to input with edge detection. The sensor starts its answer about
/// 30 µs after the line is released - before the edge detection is active.
/// The first edges of the answer can be lost. This is compensated: the
/// leading bits of the humidity are always 0 for a valid humidity
/// (DHT22: 6 bits, DHT11: 1 bit), so the lost bits are known and the
/// checksum verifies the result. On a slow board or under load a read can
/// still fail, [getValue] retries. A DHT22 is more tolerant than a DHT11.
///
/// An alternative without this limitation is the IIO kernel driver, for a
/// Raspberry Pi `dtoverlay=dht11,gpiopin=4`.
///
/// See for more
/// * [DHT example code](https://github.com/pezi/dart_periphery/blob/main/example/gpio_dht.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/dht.dart)
/// * Technical resource [seedstudio](https://wiki.seeedstudio.com/Grove-TemperatureAndHumidity_Sensor/)
class DHT {
  final int line;
  final int chip;
  final DHTmodel model;

  /// Bias of the data line during the answer of the sensor. The Grove
  /// modules have their own pull-up resistor, select
  /// [GPIObias.gpioBiasDefault] for a GPIO chip without bias support.
  GPIObias bias;

  /// Number of read attempts of [getValue]
  int retries = 3;

  DHTresult? _last;
  final Stopwatch _sinceLastRead = Stopwatch();

  /// Creates a DHT sensor instance for the [model] on the GPIO [line] of
  /// the GPIO [chip].
  DHT(this.line, this.model,
      {this.chip = 0, this.bias = GPIObias.gpioBiasPullUp});

  /// Decodes the answer of the sensor from the timestamps of the falling
  /// edges in ns, returns null for an incomplete answer or a wrong
  /// checksum.
  ///
  /// A complete answer has 42 falling edges: the start of the response
  /// pulse, the start of the first bit and the end of each of the 40 bits.
  /// Up to [DHTmodel.leadingZeroBits] bits may be missing at the start.
  static DHTresult? decode(List<int> fallingEdges, DHTmodel model) {
    if (fallingEdges.length > _edgeCount) {
      return null;
    }
    // The distances between the edges are the bits. With all edges the
    // first distance is the response pulse, not a bit.
    var first = fallingEdges.length == _edgeCount ? 1 : 0;
    var bitCount = fallingEdges.length - 1 - first;
    var missing = 40 - bitCount;
    if (bitCount < 0 || missing > model.leadingZeroBits) {
      return null;
    }
    var bytes = List.filled(5, 0);
    for (var i = 0; i < bitCount; ++i) {
      var distance = fallingEdges[first + i + 1] - fallingEdges[first + i];
      if (distance > _bitThresholdNs) {
        var bit = missing + i;
        bytes[bit ~/ 8] |= 0x80 >> (bit % 8);
      }
    }
    return decodeBytes(bytes, model);
  }

  /// Converts the 5 [bytes] of an answer, returns null for a wrong
  /// checksum.
  static DHTresult? decodeBytes(List<int> bytes, DHTmodel model) {
    if (bytes.length != 5 ||
        (bytes[0] + bytes[1] + bytes[2] + bytes[3]) & 0xff != bytes[4]) {
      return null;
    }
    double humidity;
    double temperature;
    if (model == DHTmodel.dht11) {
      humidity = bytes[0] + bytes[1] * 0.1;
      temperature = bytes[2] + (bytes[3] & 0x7f) * 0.1;
      if (bytes[3] & 0x80 != 0) {
        temperature = -temperature;
      }
    } else {
      humidity = (bytes[0] << 8 | bytes[1]) / 10.0;
      temperature = ((bytes[2] & 0x7f) << 8 | bytes[3]) / 10.0;
      if (bytes[2] & 0x80 != 0) {
        temperature = -temperature;
      }
    }
    if (humidity > 100.0) {
      return null;
    }
    return DHTresult(temperature, humidity);
  }

  /// One read attempt, returns null for a failed read.
  DHTresult? _read() {
    // Start signal: pull the line low for 20 ms.
    var gpio = GPIO(line, GPIOdirection.gpioDirOutLow, chip);
    try {
      sleep(const Duration(milliseconds: 20));
    } finally {
      // Closing the line releases it, the sensor starts its answer.
      gpio.dispose();
    }
    var config = GPIOconfig.defaultValues();
    config.direction = GPIOdirection.gpioDirIn;
    config.edge = GPIOedge.gpioEdgeFalling;
    config.bias = bias;
    gpio = GPIO.advanced(line, config, chip);
    try {
      // The answer takes about 5 ms.
      var edges = <int>[];
      var timeout = 10;
      while (edges.length < _edgeCount &&
          gpio.poll(timeout) == GPIOpolling.success) {
        edges.add(gpio.readEvent().nanoSeconds);
        timeout = 2;
      }
      return decode(edges, model);
    } finally {
      gpio.dispose();
    }
  }

  /// Returns a [DHTresult] with temperature and humidity.
  ///
  /// The sensor must not be read more often than every
  /// [DHTmodel.minInterval]: an earlier call returns the last result. A
  /// failed read is repeated up to [retries] times with this pause, so
  /// this method can block for some seconds.
  DHTresult getValue() {
    var last = _last;
    if (last != null && _sinceLastRead.elapsed < model.minInterval) {
      return last;
    }
    for (var i = 0; i < retries; ++i) {
      if (_sinceLastRead.isRunning) {
        var wait = model.minInterval - _sinceLastRead.elapsed;
        if (wait > Duration.zero) {
          sleep(wait);
        }
      }
      var result = _read();
      _sinceLastRead
        ..reset()
        ..start();
      if (result != null) {
        _last = result;
        return result;
      }
    }
    throw DHTexception('No valid answer of the sensor after $retries attempts');
  }
}

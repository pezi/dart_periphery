// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../gpio.dart';
import '../i2c.dart';
import 'extension_hat.dart';

// Resources
// https://wiki.seeedstudio.com/Grove-Relay/
// https://wiki.seeedstudio.com/Grove-2-Channel_SPDT_Relay/
// https://wiki.seeedstudio.com/Grove-4-Channel_SPDT_Relay/
// https://github.com/Seeed-Studio/Multi_Channel_Relay_Arduino_Library

/// Default address of the Grove 4-Channel SPDT Relay.
const int groveI2CrelayDefaultI2Caddress = 0x11;

/// Command of the Grove 4-Channel SPDT Relay: channel bitmask, bit 0 is
/// the first channel
const int _cmdChannelControl = 0x10;

/// Command of the Grove 4-Channel SPDT Relay: read the firmware version
const int _cmdReadFirmwareVersion = 0x13;

/// [Relay] exception
class RelayException implements Exception {
  final String errorMsg;
  @override
  String toString() => errorMsg;

  RelayException(this.errorMsg);
}

/// Base class of a relay board with one or more channels. The channels are
/// zero-based.
///
/// The relays can not be read back: this class holds the state of all
/// channels. All channels are switched off by the constructor.
///
/// * [GPIOrelay] - relay modules on GPIO lines
/// * [HatRelay] - relay modules on the digital ports of an Arduino based
///   extension hat (NanoHat Hub, GrovePi+)
/// * [GroveI2Crelay] - Grove 4-Channel SPDT Relay, an I2C device
///
/// See for more
/// * [Relay example code](https://github.com/pezi/dart_periphery/blob/main/example/relay.dart)
/// * [Source code](https://github.com/pezi/dart_periphery/blob/main/lib/src/hardware/relay.dart)
abstract class Relay {
  final List<bool> _states;

  Relay._(int channels) : _states = List.filled(channels, false) {
    if (channels < 1) {
      throw RelayException('A relay board needs at least one channel');
    }
  }

  /// Drives all coils to the given states.
  void _write(List<bool> states);

  /// Number of channels
  int get channels => _states.length;

  void _checkChannel(int channel) {
    if (channel < 0 || channel >= channels) {
      throw RelayException(
          'Invalid channel $channel: board has $channels channel(s)');
    }
  }

  /// Switches the [channel] on or off.
  void set(int channel, bool on) {
    _checkChannel(channel);
    _states[channel] = on;
    _write(_states);
  }

  /// Flips the [channel] and returns the new state.
  bool toggle(int channel) {
    _checkChannel(channel);
    set(channel, !_states[channel]);
    return _states[channel];
  }

  /// Switches all channels on or off.
  void setAll(bool on) {
    _states.fillRange(0, channels, on);
    _write(_states);
  }

  /// Returns the state of the [channel].
  bool get(int channel) {
    _checkChannel(channel);
    return _states[channel];
  }

  /// Returns the states of all channels.
  List<bool> getStates() => List.of(_states);

  /// Returns the states as a JSON string, e.g.
  /// `{"channels":2,"relay":[true,false]}`
  String toJSON() => '{"channels":$channels,"relay":[${_states.join(',')}]}';

  /// Releases all internal native resources. The relays keep their state,
  /// call [setAll] before to switch them off.
  void dispose();
}

/// Relay modules with one GPIO line per channel, e.g. the Grove Relay or
/// the Grove 2-Channel SPDT Relay.
class GPIOrelay extends Relay {
  final List<GPIO> _gpios = [];

  /// With an active low wiring the coil is energized, when the line is
  /// driven low.
  final bool activeLow;
  bool _disposed = false;

  /// Creates a relay board with one channel for each of the GPIO [lines] of
  /// the GPIO [chip], in the order of the channels.
  GPIOrelay(List<int> lines, {this.activeLow = false, int chip = 0})
      : super._(lines.length) {
    try {
      for (var line in lines) {
        // The line is opened with the level of a switched off relay.
        _gpios.add(GPIO(
            line,
            activeLow
                ? GPIOdirection.gpioDirOutHigh
                : GPIOdirection.gpioDirOutLow,
            chip));
      }
    } catch (_) {
      for (var gpio in _gpios) {
        gpio.dispose();
      }
      rethrow;
    }
  }

  @override
  void _write(List<bool> states) {
    if (_disposed) {
      throw RelayException('Relay is already disposed');
    }
    for (var i = 0; i < states.length; ++i) {
      _gpios[i].write(states[i] != activeLow);
    }
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    for (var gpio in _gpios) {
      gpio.dispose();
    }
  }
}

/// Relay modules on the digital ports of an Arduino based extension hat:
/// [NanoHatHub] or [GrovePiPlusHat].
class HatRelay extends Relay {
  final ArduinoBasedHat hat;
  final List<int> pins;

  /// With an active low wiring the coil is energized, when the pin is
  /// driven low.
  final bool activeLow;

  /// Creates a relay board with one channel for each of the digital [pins]
  /// of the [hat], in the order of the channels. The hat is not disposed
  /// by [dispose].
  HatRelay(this.hat, List<int> pins, {this.activeLow = false})
      : pins = List.of(pins),
        super._(pins.length) {
    for (var pin in pins) {
      hat.pinMode(pin, PinMode.output);
    }
    _write(_states);
  }

  @override
  void _write(List<bool> states) {
    for (var i = 0; i < states.length; ++i) {
      hat.digitalWrite(pins[i],
          states[i] != activeLow ? DigitalValue.high : DigitalValue.low);
    }
  }

  @override
  void dispose() {}
}

/// Grove 4-Channel SPDT Relay (and the 8-channel solid state variants with
/// the same protocol): an I2C device with an on-board MCU, which takes a
/// bitmask for all channels.
class GroveI2Crelay extends Relay {
  final I2C i2c;
  final int i2cAddress;

  /// Creates a relay board instance that uses the [i2c] bus with the
  /// optional [i2cAddress] and number of [channels] 1-8.
  GroveI2Crelay(this.i2c,
      [this.i2cAddress = groveI2CrelayDefaultI2Caddress, int channels = 4])
      : super._(channels) {
    if (channels > 8) {
      throw RelayException('Invalid number of channels $channels: max. 8');
    }
    _write(_states);
  }

  /// Returns the bitmask of the channel [states], bit 0 is the first
  /// channel.
  static int toBitmask(List<bool> states) {
    var mask = 0;
    for (var i = 0; i < states.length; ++i) {
      if (states[i]) {
        mask |= 1 << i;
      }
    }
    return mask;
  }

  @override
  void _write(List<bool> states) {
    i2c.writeByteReg(i2cAddress, _cmdChannelControl, toBitmask(states));
  }

  /// Returns the firmware version of the on-board MCU.
  int getFirmwareVersion() {
    return i2c.readByteReg(i2cAddress, _cmdReadFirmwareVersion);
  }

  /// The [i2c] bus is not disposed.
  @override
  void dispose() {}
}

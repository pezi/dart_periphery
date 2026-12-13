// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

/// Calibration blocks and one conversion captured from a BME680 at 0x76.
/// Return unsigned bytes just like the native I2C bus.
class _Sensor implements I2C {
  final registers = {0xd0: 0x61, 0x00: 43, 0x02: 22, 0x04: 243};
  int busyReads = 0;
  int polls = 0;

  /// Field 0 (0x1d - 0x2b) with new_data_0 set: 23.80 °C, 991.04 hPa, 45.402 %
  List<int> field = [
    128,
    0,
    89,
    23,
    160,
    120,
    84,
    0,
    73,
    161,
    128,
    0,
    0,
    0,
    32
  ];

  @override
  int readByteReg(int address, int register,
          [BitOrder order = BitOrder.msbLast,
          RegisterWidth width = RegisterWidth.bits8]) =>
      registers[register] ?? 0;

  @override
  void writeByteReg(int address, int register, int byteValue,
      [BitOrder order = BitOrder.msbLast,
      RegisterWidth width = RegisterWidth.bits8]) {
    registers[register] = byteValue;
  }

  @override
  List<int> readBytesReg(int address, int register, int len,
      [BitOrder order = BitOrder.msbLast,
      RegisterWidth width = RegisterWidth.bits8]) {
    switch (register) {
      case 0x89:
        return [
          0x00, 0x80, 0x67, 0x03, 0xe0, 0x50, 0x8b, 0xe4, //
          0xd7, 0x58, 0x00, 0x7f, 0x1c, 0xb1, 0xff, 0x13, //
          0x1e, 0x00, 0x00, 0x90, 0x00, 0x65, 0xf1, 0x1e, 0x84
        ];
      case 0xe1:
        return [
          0x40, 0xcb, 0x27, 0x00, 0x2d, 0x14, 0x78, 0x9c, //
          0xef, 0x65, 0xbf, 0xd0, 0xd9, 0x12, 0x67, 0x00
        ];
      case 0x1d:
        polls++;
        if (busyReads > 0) {
          busyReads--;
          return [32, 0, 128, 0, 0, 128, 0, 0, 128, 0, 128, 0, 0, 0, 4];
        }
        return List.of(field);
      default:
        throw StateError('Unexpected register $register');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('BME680 compensates unsigned register bytes with signed coefficients',
      () {
    // Includes unsigned P1 = 0x8b50, signed P2 = -10268, H7 = -100
    // and a signed range switching error of -1 (upper nibble of 0xf3).
    final reading = BME680(_Sensor()).getValues();
    expect(reading.temperature, 23.8);
    expect(reading.pressure, 991.04);
    expect(reading.humidity, 45.402);
    expect(reading.gasResistance, 12976914);
  });

  test('BME680 skips stale fields until new_data_0 is set', () {
    final bus = _Sensor();
    final sensor = BME680(bus);
    bus.polls = 0;
    bus.busyReads = 2;
    final reading = sensor.getValues();
    expect(bus.polls, 3);
    expect(reading.temperature, 23.8);
  });

  test('BME680 times out when no measurement becomes ready', () {
    final bus = _Sensor();
    final sensor = BME680(bus);
    bus.busyReads = sensorReadRetryCounter;
    expect(sensor.getValues, throwsA(isA<BME680exception>()));
  });

  test('BME680 includes the heater delay and signed heater correction', () {
    final bus = _Sensor();
    bus.registers[0x00] = 0xff; // res_heat_val = -1
    final sensor = BME680(bus);
    final duration = sensor.getProfileDuration();
    sensor.setGasConfig(HeaterProfile.profile0, 320, 150);
    expect(sensor.getProfileDuration(), duration + 150);
    expect(bus.registers[0x5a], 130);
  });

  test('BME680 passes the ambient temperature in whole degree Celsius', () {
    // Expected res_heat_0 values are from calc_res_heat() of the Bosch
    // BME68x SensorAPI with amb_temp = 24. An ambient temperature in
    // 1/100 degree Celsius (2380) results in 85 and 94.
    final bus = _Sensor();
    final sensor = BME680(bus);
    sensor.setGasConfig(HeaterProfile.profile0, 210, 100);
    expect(bus.registers[0x5a], 84);
    sensor.setGasConfig(HeaterProfile.profile0, 245, 100);
    expect(bus.registers[0x5a], 93);
  });

  test('BME680 keeps the heater duration of each heater profile', () {
    final bus = _Sensor();
    final sensor = BME680(bus);
    final duration = sensor.getProfileDuration();
    sensor.setGasConfig(HeaterProfile.profile1, 300, 1000);
    sensor.setGasConfig(HeaterProfile.profile0, 320, 150);
    expect(bus.registers[0x64], 101); // gas_wait_0: 37 * 4 ms
    expect(bus.registers[0x65], 190); // gas_wait_1: 62 * 16 ms
    expect(sensor.getProfileDuration(), duration + 150);
    sensor.setGasHeaterProfile(HeaterProfile.profile1);
    expect(sensor.getProfileDuration(), duration + 1000);
    sensor.setGasHeaterProfile(HeaterProfile.profile0);
    expect(sensor.getProfileDuration(), duration + 150);
  });

  test('BME680 setProfileDuration writes the heater duration to the sensor',
      () {
    final bus = _Sensor();
    final sensor = BME680(bus);
    final duration = sensor.getProfileDuration();
    sensor.setProfileDuration(duration + 100);
    expect(bus.registers[0x64], 89); // gas_wait_0: 25 * 4 ms
    expect(sensor.getProfileDuration(), duration + 100);
    sensor.setProfileDuration(0);
    expect(bus.registers[0x64], 0);
    expect(sensor.getProfileDuration(), duration);
  });

  test('BME680 air quality score follows the gas resistance in Ohm', () {
    final bus = _Sensor();
    final sensor = BME680(bus);
    // Gas ADC 0 in range 0, valid and heater stable: 12976914 Ohm.
    bus.field = [128, 0, 89, 23, 160, 120, 84, 0, 73, 161, 128, 0, 0, 0, 48];
    var reading = sensor.getValues();
    expect(reading.gasResistance, 12976914);
    // Humidity 45 %: 55 / 60 * 25, gas at or above the average: 75
    expect(reading.airQualityScore, closeTo(97.9167, 0.0001));
    // Gas ADC 1023 in range 15 is the lowest resistance: 177 Ohm.
    bus.field = [128, 1, 89, 23, 160, 120, 84, 0, 73, 161, 128, 0, 0, 255, 255];
    reading = sensor.getValues();
    expect(reading.gasResistance, 177);
    expect(reading.isGasMeasurementValid, true);
    expect(reading.isHeaterTempStable, true);
    // Gas: 177 / ((12976914 + 177) / 50) * 75
    expect(reading.airQualityScore, closeTo(22.9678, 0.0001));
  });

  test('BME680 air quality score ignores unusable gas readings', () {
    final bus = _Sensor();
    // The reading of the constructor has no stable heater.
    final sensor = BME680(bus);
    var reading = sensor.getValues();
    expect(reading.isGasMeasurementValid, true);
    expect(reading.isHeaterTempStable, false);
    expect(reading.airQualityScore, 0);
    // 12976914 Ohm, valid and heater stable
    bus.field = [128, 0, 89, 23, 160, 120, 84, 0, 73, 161, 128, 0, 0, 0, 48];
    expect(sensor.getValues().airQualityScore, closeTo(97.9167, 0.0001));
    // 177 Ohm, heater not stable (0xef) and then not valid (0xdf): the
    // score is kept and the readings do not enter the average.
    for (final flags in [0xef, 0xdf]) {
      bus.field = [
        128,
        0,
        89,
        23,
        160,
        120,
        84,
        0,
        73,
        161,
        128,
        0,
        0,
        255,
        flags
      ];
      reading = sensor.getValues();
      expect(reading.gasResistance, 177);
      expect(reading.airQualityScore, closeTo(97.9167, 0.0001));
    }
    // 177 Ohm, usable: the average holds the two usable readings only.
    bus.field = [128, 0, 89, 23, 160, 120, 84, 0, 73, 161, 128, 0, 0, 255, 255];
    expect(sensor.getValues().airQualityScore, closeTo(22.9678, 0.0001));
  });
}

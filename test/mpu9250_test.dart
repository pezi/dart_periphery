// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

MPU9250result result(MPU9250vector accel, [MPU9250vector? mag]) =>
    MPU9250result(accel, const MPU9250vector(0, 0, 0), mag, 25.0);

void main() {
  group('MPU9250 angles', () {
    test('flat board', () {
      var r = result(const MPU9250vector(0, 0, 1));
      expect(r.roll, closeTo(0, 1e-9));
      expect(r.pitch, closeTo(0, 1e-9));
      expect(r.gForce, closeTo(1, 1e-9));
      expect(r.heading, isNull);
    });

    test('roll and pitch', () {
      expect(result(const MPU9250vector(0, 1, 0)).roll, closeTo(90, 1e-9));
      expect(result(const MPU9250vector(0, 1, 1)).roll, closeTo(45, 1e-9));
      expect(result(const MPU9250vector(-1, 0, 0)).pitch, closeTo(90, 1e-9));
      expect(result(const MPU9250vector(1, 0, 1)).pitch, closeTo(-45, 1e-9));
    });

    test('heading 0 - 360', () {
      const flat = MPU9250vector(0, 0, 1);
      expect(result(flat, const MPU9250vector(20, 0, 0)).heading,
          closeTo(0, 1e-9));
      expect(result(flat, const MPU9250vector(0, 20, 0)).heading,
          closeTo(90, 1e-9));
      expect(result(flat, const MPU9250vector(0, -20, 0)).heading,
          closeTo(270, 1e-9));
      expect(result(flat, const MPU9250vector(-20, -20, 0)).heading,
          closeTo(225, 1e-9));
    });

    test('g-force and temperature', () {
      expect(result(const MPU9250vector(3, 4, 12)).gForce, closeTo(13, 1e-9));
      expect(MPU9250.convertTemperature(0), closeTo(21.0, 1e-9));
    });
  });

  test('IMU10DOF altitude', () {
    var motion = result(const MPU9250vector(0, 0, 1));
    expect(IMU10DOFresult(motion, 20, 1013.25).getAltitude(), closeTo(0, 1e-6));
    expect(IMU10DOFresult(motion, 20, 900).getAltitude(), closeTo(988, 2));
    expect(IMU10DOFresult(motion, 20, 1013.25).toJSON(),
        contains('"heading":null'));
  });
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

void main() {
  group('Ultrasonic conversion', () {
    test('echo time to distance', () {
      // 1 ms echo pulse: 343 mm there and back = 171.5 mm distance
      expect(Ultrasonic.echoTimeToDistance(1000000), closeTo(171.5, 1e-9));
      // 3.5 m target: about 20.4 ms
      expect(Ultrasonic.echoTimeToDistance(20408163), closeTo(3500, 0.01));
      expect(Ultrasonic.echoTimeToDistance(0), 0);
    });

    test('custom speed of sound', () {
      expect(
          Ultrasonic.echoTimeToDistance(1000000, 331.3), closeTo(165.65, 1e-9));
    });

    test('speed of sound depends on the temperature', () {
      expect(Ultrasonic.speedOfSoundAt(0), closeTo(331.3, 1e-9));
      expect(Ultrasonic.speedOfSoundAt(20), closeTo(343.42, 1e-9));
    });
  });
}

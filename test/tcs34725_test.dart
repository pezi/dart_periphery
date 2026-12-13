// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

void main() {
  group('TCS34725 calculation', () {
    const time = TCS34725integrationTime.time154ms;
    const gain = TCS34725gain.gain4x;

    test('integration time', () {
      expect(time.cycles, 64);
      expect(time.millis, closeTo(153.6, 1e-9));
      expect(time.maxCount, 65535);
      expect(TCS34725integrationTime.time2p4ms.maxCount, 1024);
      expect(TCS34725integrationTime.time614ms.cycles, 256);
    });

    test('lux and color temperature (DN40)', () {
      // IR = (1000 + 1200 + 800 - 2600) / 2 = 200
      var r = TCS34725result(1000, 1200, 800, 2600, time, gain);
      expect(r.isSaturated, false);
      // G1 = 0.136 * 800 + 1000 - 0.444 * 600 = 842.4
      // CPL = 153.6 * 4 / 310
      expect(r.lux, closeTo(842.4 / (153.6 * 4 / 310), 1e-9));
      // CT = 3810 * 600 / 800 + 1391
      expect(r.colorTemperature, closeTo(4248.5, 1e-9));
    });

    test('glass attenuation scales the lux value', () {
      var plain = TCS34725result(1000, 1200, 800, 2600, time, gain);
      var glass = TCS34725result(1000, 1200, 800, 2600, time, gain, 2.0);
      expect(glass.lux, closeTo(plain.lux! * 2, 1e-9));
    });

    test('saturation', () {
      var r = TCS34725result(30000, 30000, 30000, 65535, time, gain);
      expect(r.isSaturated, true);
      expect(r.lux, isNull);
      expect(r.colorTemperature, isNull);
      expect(r.toJSON(), contains('"lux":null'));
      // 24 ms: max count 10240, 25% ripple margin
      var short = TCS34725integrationTime.time24ms;
      expect(TCS34725result(0, 0, 0, 7680, short, gain).isSaturated, true);
      expect(TCS34725result(0, 0, 0, 7679, short, gain).isSaturated, false);
    });

    test('darkness', () {
      var r = TCS34725result(0, 0, 0, 0, time, gain);
      expect(r.rgb, 0);
      expect(r.lux, 0);
      expect(r.colorTemperature, isNull);
    });

    test('RGB bytes', () {
      var r = TCS34725result(2600, 1300, 0, 2600, time, gain);
      expect(r.red, 255);
      // int(0.5 * 256) / 255 = 128 / 255, gamma 2.5
      expect(r.green, 45);
      expect(r.blue, 0);
      expect(r.rgb, 0xff2d00);
    });
  });
}

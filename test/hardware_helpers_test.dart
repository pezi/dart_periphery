// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

List<int> frame(String hex) => [0x02, ...hex.codeUnits, 0x03];

void main() {
  group('RDM630 frame parser', () {
    // 0F ^ 00 ^ 24 ^ AD ^ AB = 2D
    const tag = '0F0024ADAB';
    const valid = '${tag}2D';

    test('checksum', () {
      expect(RDM630parser.isChecksumValid(valid), true);
      expect(RDM630parser.isChecksumValid('${tag}2E'), false);
      expect(RDM630parser.isChecksumValid(tag), false);
      expect(RDM630parser.isChecksumValid('0F0024ADABZZ'), false);
    });

    test('valid frame', () {
      var parser = RDM630parser();
      expect(parser.feedAll(frame(valid)), tag);
      // lower case hex characters are accepted, the tag is upper case
      expect(parser.feedAll(frame(valid.toLowerCase())), tag);
    });

    test('frame split over several reads', () {
      var parser = RDM630parser();
      var bytes = frame(valid);
      expect(parser.feedAll(bytes.sublist(0, 5)), isNull);
      expect(parser.feedAll(bytes.sublist(5)), tag);
    });

    test('invalid frames are dropped', () {
      var parser = RDM630parser();
      expect(parser.feedAll(frame('${tag}00')), isNull); // checksum
      expect(parser.feedAll(frame(tag)), isNull); // too short
      expect(parser.feedAll(frame('${valid}00')), isNull); // too long
      expect(parser.feedAll(frame('0F00\n4ADAB2D')), isNull); // noise
      expect(parser.feedAll([...valid.codeUnits, 0x03]), isNull); // no STX
    });

    test('resync on a second STX and after noise', () {
      var parser = RDM630parser();
      expect(parser.feedAll([0x02, 0x30, 0x46, ...frame(valid)]), tag);
      expect(parser.feedAll([0xff, 0x03, 0x41, ...frame(valid), 0x00]), tag);
    });
  });

  group('SHT1x conversion', () {
    test('temperature', () {
      expect(SHT1x.convertTemperature(6400), closeTo(24.34, 1e-9));
      expect(SHT1x.convertTemperature(6400, sht1xD1at5V), closeTo(23.9, 1e-9));
    });

    test('humidity', () {
      // linear part at 25 °C: -2.0468 + 0.0367 * 1500 - 1.5955e-6 * 1500²
      expect(SHT1x.convertHumidity(1500, 25.0), closeTo(49.413325, 1e-6));
      // temperature compensation: (35 - 25) * (0.01 + 0.00008 * 1500)
      expect(SHT1x.convertHumidity(1500, 35.0), closeTo(50.713325, 1e-6));
      // clamped to the physical range
      expect(SHT1x.convertHumidity(0, 25.0), 0.0);
      expect(SHT1x.convertHumidity(3500, 25.0), 100.0);
    });
  });

  group('Relay', () {
    test('I2C channel bitmask', () {
      expect(GroveI2Crelay.toBitmask([false, false, false, false]), 0);
      expect(GroveI2Crelay.toBitmask([true, false, false, true]), 0x09);
      expect(GroveI2Crelay.toBitmask([true, true, true, true]), 0x0f);
    });
  });

  group('Speaker', () {
    test('built-in melody', () {
      expect(speakerMelody.length, 7);
      expect(speakerMelody.first.frequency, 262);
      expect(speakerMelody.last.duration, Duration(milliseconds: 500));
    });
  });
}

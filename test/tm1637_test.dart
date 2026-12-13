// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

void main() {
  group('TM1637 segment encoding', () {
    test('digits', () {
      expect(TM1637.encodeDigit(0), 0x3F);
      expect(TM1637.encodeDigit(8), 0x7F);
      expect(TM1637.encodeDigit(15), 0x71);
      expect(() => TM1637.encodeDigit(16), throwsA(isA<TM1637exception>()));
    });

    test('time', () {
      expect(TM1637.encodeTime(12, 34), [0x06, 0x5B | 0x80, 0x4F, 0x66]);
      expect(TM1637.encodeTime(9, 5, false), [0x3F, 0x6F, 0x3F, 0x6D]);
      expect(() => TM1637.encodeTime(100, 0), throwsA(isA<TM1637exception>()));
    });

    test('number', () {
      expect(TM1637.encodeNumber(42), [0, 0, 0x66, 0x5B]);
      expect(TM1637.encodeNumber(42, true), [0x3F, 0x3F, 0x66, 0x5B]);
      expect(TM1637.encodeNumber(-7), [0, 0, 0x40, 0x07]);
      expect(TM1637.encodeNumber(-7, true), [0x40, 0x3F, 0x3F, 0x07]);
      expect(TM1637.encodeNumber(9999), [0x6F, 0x6F, 0x6F, 0x6F]);
      expect(TM1637.encodeNumber(0), [0, 0, 0, 0x3F]);
      expect(() => TM1637.encodeNumber(10000), throwsA(isA<TM1637exception>()));
      expect(() => TM1637.encodeNumber(-1000), throwsA(isA<TM1637exception>()));
    });

    test('text', () {
      expect(TM1637.encodeText('--:--'), [0x40, 0x40 | 0x80, 0x40, 0x40]);
      expect(TM1637.encodeText('12:34'), TM1637.encodeTime(12, 34));
      expect(TM1637.encodeText('A'), [0x77, 0, 0, 0]);
      expect(TM1637.encodeText(''), [0, 0, 0, 0]);
      expect(() => TM1637.encodeText('12345'), throwsA(isA<TM1637exception>()));
      expect(() => TM1637.encodeText('x'), throwsA(isA<TM1637exception>()));
    });
  });
}

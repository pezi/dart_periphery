// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:dart_periphery/dart_periphery.dart';
import 'package:test/test.dart';

/// Timestamps of the falling edges of a DHT answer with the 5 [bytes].
List<int> dhtEdges(List<int> bytes) {
  var t = 1000000;
  var edges = [t];
  // response pulse: 80 µs low, 80 µs high
  t += 160000;
  edges.add(t);
  for (var byte in bytes) {
    for (var bit = 7; bit >= 0; --bit) {
      t += byte & (1 << bit) != 0 ? 120000 : 77000;
      edges.add(t);
    }
  }
  return edges;
}

void main() {
  group('DHT decoding', () {
    // 65.2 %, 35.1 °C
    const dht22 = [0x02, 0x8C, 0x01, 0x5F, 0xEE];
    // 45 %, 23.4 °C
    const dht11 = [45, 0, 23, 4, 72];

    test('bytes', () {
      var r = DHT.decodeBytes(dht22, DHTmodel.dht22)!;
      expect(r.humidity, closeTo(65.2, 1e-9));
      expect(r.temperature, closeTo(35.1, 1e-9));
      r = DHT.decodeBytes(dht11, DHTmodel.dht11)!;
      expect(r.humidity, closeTo(45.0, 1e-9));
      expect(r.temperature, closeTo(23.4, 1e-9));
      // negative temperature -10.1 °C
      r = DHT.decodeBytes([0x02, 0x8C, 0x80, 0x65, 0x73], DHTmodel.dht22)!;
      expect(r.temperature, closeTo(-10.1, 1e-9));
      // wrong checksum
      expect(DHT.decodeBytes([0x02, 0x8C, 0x01, 0x5F, 0xEF], DHTmodel.dht22),
          isNull);
    });

    test('complete answer', () {
      var edges = dhtEdges(dht22);
      expect(edges.length, 42);
      var r = DHT.decode(edges, DHTmodel.dht22)!;
      expect(r.humidity, closeTo(65.2, 1e-9));
      expect(r.temperature, closeTo(35.1, 1e-9));
      expect(DHT.decode(dhtEdges(dht11), DHTmodel.dht11)!.temperature,
          closeTo(23.4, 1e-9));
    });

    test('lost edges at the start', () {
      var edges = dhtEdges(dht22);
      for (var lost = 1; lost <= 7; ++lost) {
        var r = DHT.decode(edges.sublist(lost), DHTmodel.dht22);
        expect(r?.humidity, closeTo(65.2, 1e-9), reason: '$lost lost');
      }
      // more than 6 lost bits
      expect(DHT.decode(edges.sublist(8), DHTmodel.dht22), isNull);
      // DHT11: only the top bit is known
      edges = dhtEdges(dht11);
      expect(DHT.decode(edges.sublist(2), DHTmodel.dht11)?.humidity, 45.0);
      expect(DHT.decode(edges.sublist(3), DHTmodel.dht11), isNull);
    });

    test('garbage', () {
      expect(DHT.decode([], DHTmodel.dht22), isNull);
      expect(DHT.decode([1, 2, 3], DHTmodel.dht22), isNull);
      expect(DHT.decode(List.generate(50, (i) => i * 80000), DHTmodel.dht22),
          isNull);
    });
  });

  group('BMP085', () {
    // worked example of the datasheet
    const c = BMP085calibration(
        408, -72, -14383, 32741, 32757, 23153, 6190, 4, -32768, -8711, 2868);

    test('datasheet example', () {
      var (temperature, pressure) = BMP085.compensate(c, 27898, 23843);
      expect(temperature, 15.0);
      expect(pressure, 69964);
    });

    test('calibration bytes', () {
      var bytes = <int>[];
      for (var v in [
        408, -72, -14383, 32741, 32757, 23153, 6190, 4, -32768, -8711, 2868 //
      ]) {
        bytes.addAll([(v >> 8) & 0xff, v & 0xff]);
      }
      var parsed = BMP085calibration.fromBytes(bytes);
      expect(parsed.ac2, -72);
      expect(parsed.ac4, 32741);
      expect(parsed.mb, -32768);
      expect(parsed.mc, -8711);
      expect(() => BMP085calibration.fromBytes(List.filled(22, 0xff)),
          throwsA(isA<BMP085exception>()));
    });

    test('altitude', () {
      expect(BMP085result(15, 1013.25).getAltitude(), closeTo(0, 1e-6));
      expect(BMP085result(15, 699.64).getAltitude(), closeTo(3016, 2));
    });
  });

  group('NFC tag', () {
    List<int> area(List<int> ndef) =>
        [0xE1, 0x40, 0x40, 0x00, 0x03, ndef.length, ...ndef, 0xFE, 0, 0];

    test('empty', () {
      expect(NFCtagContent.parse(List.filled(64, 0)).kind, NFCtagKind.empty);
      expect(NFCtagContent.parse(List.filled(64, 0xff)).kind, NFCtagKind.empty);
      expect(NFCtagContent.parse([0xE1, 0x40, 0x40, 0x00, 0xFE]).kind,
          NFCtagKind.empty);
      expect(NFCtagContent.parse([0xE1, 0x40, 0x40, 0x00, 0x03, 0x00]).kind,
          NFCtagKind.empty);
      expect(
          NFCtagContent.parse(List.filled(64, 0)).toJSON(), '{"kind":"empty"}');
    });

    test('text record', () {
      var record = [0xD1, 0x01, 0x08, 0x54, 0x02, ...'enHello'.codeUnits];
      var c = NFCtagContent.parse(area(record));
      expect(c, const NFCtagContent(NFCtagKind.text, 'Hello'));
      expect(c.toJSON(), '{"kind":"text","value":"Hello"}');
    });

    test('URI record', () {
      var record = [0xD1, 0x01, 0x09, 0x55, 0x04, ...'seeed.cc'.codeUnits];
      expect(NFCtagContent.parse(area(record)),
          const NFCtagContent(NFCtagKind.uri, 'https://seeed.cc'));
    });

    test('other content', () {
      // unknown record type
      var record = [0xD2, 0x01, 0x02, 0x78, 0xDE, 0xAD];
      expect(NFCtagContent.parse(area(record)),
          const NFCtagContent(NFCtagKind.data, 'DEAD'));
      // no capability container
      expect(NFCtagContent.parse([0x01, 0x02, 0x03, 0x04]),
          const NFCtagContent(NFCtagKind.data, '01020304'));
      // truncated record
      expect(NFCtagContent.parseRecord([0xD1, 0x01]).kind, NFCtagKind.data);
    });
  });

  group('Misc', () {
    test('MMA7660 raw conversion', () {
      var r = MMA7660result.fromRaw(0, 0, 21);
      expect(r.z, closeTo(0.9845, 1e-3));
      expect(r.roll, closeTo(0, 1e-9));
      expect(r.pitch, closeTo(0, 1e-9));
      // 6 bit two's complement: 63 = -1, 32 = -32
      expect(MMA7660result.fromRaw(63, 32, 0).x, closeTo(-1 / 21.33, 1e-9));
      expect(MMA7660result.fromRaw(63, 32, 0).y, closeTo(-32 / 21.33, 1e-9));
    });

    test('ISL29125 color and lux', () {
      var r = ISL29125result(65535, 32768, 0, ISL29125range.lux10000);
      expect(r.red, 255);
      expect(r.green, 128);
      expect(r.blue, 0);
      expect(r.lux, closeTo(5000, 1));
      expect(r.toJSON(), '{"lux":5000,"red":255,"green":128,"blue":0}');
      var dark = ISL29125result(0, 0, 0, ISL29125range.lux375);
      expect(dark.hasColor, false);
      expect(dark.rgb, 0);
    });

    test('Chirp moisture', () {
      expect(Chirp.toPercent(240, 240, 550), 0);
      expect(Chirp.toPercent(550, 240, 550), 100);
      expect(Chirp.toPercent(395, 240, 550), 50);
      expect(Chirp.toPercent(100, 240, 550), 0);
      expect(Chirp.toPercent(900, 240, 550), 100);
    });

    test('PPD42NS curve', () {
      expect(PPD42NS.ratioToConcentration(0), closeTo(0.62, 1e-9));
      expect(PPD42NS.ratioToConcentration(1), closeTo(517.92, 1e-9));
      expect(PPD42NS.ratioToConcentration(10), closeTo(5920.62, 1e-9));
    });
  });
}

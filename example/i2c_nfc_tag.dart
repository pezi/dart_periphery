// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove NFC Tag - M24LR64E-R dual-interface EEPROM
///
/// https://wiki.seeedstudio.com/Grove-NFC_Tag/
///
/// Write a text or a URL to the tag with a phone (NFC app, ISO 15693 /
/// NFC-V tag) - this example prints the content whenever it changes.
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian), 4 BPI-F3
  var i2c = I2C(1);
  try {
    print('Dart version: ${Platform.version}');
    print("dart_periphery Version: $dartPeripheryVersion");
    print("c-periphery Version   : ${getCperipheryVersion()}");
    print('I2C info: ${i2c.getI2Cinfo()}');
    print("Grove NFC Tag");

    var tag = NFCtag(i2c);
    NFCtagContent? last;
    while (true) {
      var content = tag.readContent();
      if (content != last) {
        last = content;
        print(content.toJSON());
      }
      sleep(Duration(seconds: 1));
    }
  } finally {
    i2c.dispose();
  }
}

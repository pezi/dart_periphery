// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:dart_periphery/dart_periphery.dart';

/// Grove 125KHz RFID Reader (RDM630/RDM6300 style) for EM4100 tags
///
/// https://wiki.seeedstudio.com/Grove-125KHz_RFID_Reader/
///
/// The jumper of the reader must be set to the UART mode. Connect the TX
/// pin of the reader to the RX pin of the board.
///
/// Usage:
///   dart example/serial_rfid.dart                  /dev/serial0
///   dart example/serial_rfid.dart /dev/ttyS1       e.g. Armbian
void main(List<String> args) {
  print('Dart version: ${Platform.version}');
  print("dart_periphery Version: $dartPeripheryVersion");
  print("c-periphery Version   : ${getCperipheryVersion()}");

  // RasperyPi (for Armbian use e.g. /dev/ttyS1)
  var path = args.isEmpty ? '/dev/serial0' : args[0];
  var reader = RDM630(path);
  try {
    print('Serial interface info: ${reader.serial.getSerialInfo()}');
    print('Waiting for a tag ...');
    while (true) {
      // The reader repeats the tag, while it is held near the antenna.
      // readNewTag() reports the same tag only once within 2 seconds.
      var tag = reader.readNewTag();
      if (tag != null) {
        print('{"tag": "$tag"}');
      }
    }
  } finally {
    reader.dispose();
  }
}


# dart_periphery

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/header.jpg "Title")

[![pub package](https://img.shields.io/pub/v/dart_periphery.svg)](https://pub.dartlang.org/packages/dart_periphery)
[![Pub Points](https://img.shields.io/pub/points/dart_periphery)](https://pub.dev/packages/dart_periphery/score)
[![All Contributors](https://img.shields.io/github/contributors/pezi/dart_periphery)](https://github.com/pezi/dart_periphery/graphs/contributors)
[![BSD License](https://img.shields.io/github/license/pezi/dart_periphery)](https://opensource.org/license/bsd-3-clause)

## 📣 Important hints

The repository’s [Wiki](https://github.com/pezi/dart_periphery/wiki) is now enabled.

## 📖 Introduction

**dart_periphery** is a Dart port of the native [c-periphery library](https://github.com/vsergeev/c-periphery) (v2.5.2) 
for Linux Peripheral I/O (GPIO, LED, PWM, SPI, I2C, MMIO and Serial peripheral I/O). This package 
is designed for System on Chips (SoCs) such as Raspberry Pi, NanoPi, Banana Pi, and others.

### What is c-periphery?

Abstract from the project web site:

>c-periphery is a small C library for
>
>* GPIO,
>* LED,
>* PWM,
>* SPI,
>* I2C,
>* MMIO (Memory Mapped I/O)
>* Serial peripheral I/O
>
>interface access in userspace Linux. c-periphery simplifies and consolidates the native Linux APIs to these interfaces. c-periphery is useful in embedded Linux environments (including Raspberry Pi, BeagleBone, etc. platforms) for interfacing with external peripherals. c-periphery is re-entrant, has no dependencies outside the standard C library and Linux, compiles into a static library for easy integration with other projects, and is MIT licensed

**dart_periphery** binds the c-periphery library with the help of the [dart:ffi](https://dart.dev/guides/libraries/c-interop) mechanism. 
Nevertheless, **dart_periphery** tries to be close as possible to the original library. 
See the following [documentation](https://github.com/vsergeev/c-periphery/tree/master/docs). Thanks to **Vanya Sergeev** for his great job!

## 🤔 Why c-periphery?

The number of GPIO libraries/interfaces is shrinking:

* The widely used wiringpi library is [deprecated](https://hackaday.com/2019/09/18/wiringpi-library-to-be-deprecated).
* GPIO sysfs is [deprecated](https://www.raspberrypi.org/forums/viewtopic.php?t=274416).

**dart_periphery**

* [GPIO](#gpio) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/GPIO-class.html)
* [I2C](#i2c) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/I2C-class.html)
* [SPI](#spi) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/SPI-class.html)
* [Serial](#serial) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/Serial-class.html)
* [PWM](#pwm) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/PWM-class.html)
* [Led](#led) (onboard leds) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/Led-class.html)
* [MMIO](#mmio) (Memory Mapped I/O) example / [API](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/MMIO-class.html)
* [ADC](#adc) (Analog Digital Converter) example / [API-Grove](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/GroveBaseHat-class.html), [API-NanoHatHub](https://pub.dev/documentation/dart_periphery/latest/dart_periphery/NanoHatHub-class.html), [PCF8591](https://github.com/pezi/dart_periphery/blob/main/example/i2c_pcf8591.dart)
* DAC (Digital Analog Converter) example / [PCF8591](https://github.com/pezi/dart_periphery/blob/main/example/i2c_pcf8591.dart)


## 🪧 Examples

### GPIO

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/pi.jpg "Led demo")

``` dart
import 'package:dart_periphery/dart_periphery.dart';
import 'dart:io';

void main() {
  var config = GPIOconfig.defaultValues();
  config.direction = GPIOdirection.gpioDirOut;
  print('Native c-periphery Version :  ${getCperipheryVersion()}');
  print('GPIO test');
  var gpio = GPIO(18, GPIOdirection.gpioDirOut);
  var gpio2 = GPIO(16, GPIOdirection.gpioDirOut);
  var gpio3 = GPIO.advanced(5, config);

  print('GPIO info: ' + gpio.getGPIOinfo());

  print('GPIO native file handle: ${gpio.getGPIOfd()}');
  print('GPIO chip name: ${gpio.getGPIOchipName()}');
  print('GPIO chip label: ${gpio.getGPIOchipLabel()}');
  print('GPIO chip name: ${gpio.getGPIOchipName()}');
  print('GPIO chip label: ${gpio.getGPIOchipLabel()}');

  for (var i = 0; i < 10; ++i) {
    gpio.write(true);
    gpio2.write(true);
    gpio3.write(true);
    sleep(Duration(milliseconds: 200));
    gpio.write(false);
    gpio2.write(false);
    gpio3.write(false);
    sleep(Duration(milliseconds: 200));
  }

  gpio.dispose();
  gpio2.dispose();
  gpio3.dispose();
}

```

### I2C

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/bme280.jpg "BME280 Sensor")

``` dart
import 'package:dart_periphery/dart_periphery.dart';

/// https://wiki.seeedstudio.com/Grove-Barometer_Sensor-BME280/
/// Grove - Temp&Humi&Barometer Sensor (BME280) is a breakout board for Bosch BMP280 high-precision,
/// low-power combined humidity, pressure, and temperature sensor.
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian)
  var i2c = I2C(1);
  try {
    print('I2C info:' + i2c.getI2Cinfo());
    var bme280 = BME280(i2c);
    var r = bme280.getValues();
    print('Temperature [°] ${r.temperature.toStringAsFixed(1)}');
    print('Humidity [%] ${r.humidity.toStringAsFixed(1)}');
    print('Pressure [hPa] ${r.pressure.toStringAsFixed(1)}');
  } finally {
    i2c.dispose();
  }
}

```

___

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/sht31.jpg "SHT31 Sensor")

``` dart
import 'package:dart_periphery/dart_periphery.dart';

/// Grove - Temp&Humi Sensor(SHT31) is a highly reliable, accurate,
/// quick response and integrated temperature & humidity sensor.
void main() {
  // Select the right I2C bus number /dev/i2c-?
  // 1 for Raspberry Pi, 0 for NanoPi (Armbian), 2 Banana Pi (Armbian)
  var i2c = I2C(1);
  try {
    var sht31 = SHT31(i2c);
    print(sht31.getStatus());
    print('Serial number ${sht31.getSerialNumber()}');
    print('Sensor heater active: ${sht31.isHeaterOn()}');
    var r = sht31.getValues();
    print('SHT31 [t°] ${r.temperature.toStringAsFixed(2)}');
    print('SHT31 [%°] ${r.humidity.toStringAsFixed(2)}');
  } finally {
    i2c.dispose();
  }
}
```

### SPI

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/bme280_spi.jpg "BME280 SPI Sensor")

``` dart
import 'package:dart_periphery/dart_periphery.dart';

void main() {
  var spi = SPI(0, 0, SPImode.mode0, 1000000);
  try {
    print('SPI info:' + spi.getSPIinfo());
    var bme280 = BME280.spi(spi);
    var r = bme280.getValues();
    print('Temperature [°] ${r.temperature.toStringAsFixed(1)}');
    print('Humidity [%] ${r.humidity.toStringAsFixed(1)}');
    print('Pressure [hPa] ${r.pressure.toStringAsFixed(1)}');
  } finally {
    spi.dispose();
  }
}
````

### Serial

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/cozir.jpg "CozIR Sensor")

``` dart
import 'package:dart_periphery/dart_periphery.dart';
import 'dart:io';

///
/// [COZIR CO2 Sensor](https://co2meters.com/Documentation/Manuals/Manual_GC_0024_0025_0026_Revised8.pdf)
///
void main() {
  print('Serial test - COZIR CO2 Sensor');
  var s = Serial('/dev/serial0', Baudrate.b9600);
  try {
    print('Serial interface info: ' + s.getSerialInfo());

    // Return firmware version and sensor serial number - two lines
    s.writeString('Y\r\n');
    var event = s.read(256, 1000);
    print(event.toString());

    // Request temperature, humidity and CO2 level.
    s.writeString('M 4164\r\n');
    // Select polling mode
    s.writeString('K 2\r\n');
    // print any response
    event = s.read(256, 1000);
    print('Response ${event.toString()}');
    sleep(Duration(seconds: 1));
    for (var i = 0; i < 5; ++i) {
      s.writeString('Q\r\n');
      event = s.read(256, 1000);
      print(event.toString());
      sleep(Duration(seconds: 5));
    }
  } finally {
    s.dispose();
  }
}
```

### Led

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/led.jpg "Power led")

``` dart
import 'package:dart_periphery/dart_periphery.dart';
import 'dart:io';

void main() {
  /// Nano Pi power led - see 'ls /sys/class/leds/'
  var led = Led('nanopi:red:pwr');
  try {
    print('Led handle: ${led.getLedInfo()}');
    print('Led name: ${led.getLedName()}');
    print('Led brightness: ${led.getBrightness()}');
    print('Led maximum brightness: ${led.getMaxBrightness()}');
    var inverse = !led.read();
    print('Original led status: ${(!inverse)}');
    print('Toggle led');
    led.write(inverse);
    sleep(Duration(seconds: 5));
    inverse = !inverse;
    print('Toggle led');
    led.write(inverse);
    sleep(Duration(seconds: 5));
    print('Toggle led');
    inverse = !inverse;
    led.write(inverse);
    sleep(Duration(seconds: 5));
    print('Toggle led');
    led.write(!inverse);
  } finally {
    led.dispose();
  }
}

```

### PWM

Ensure that PWM is correctly enabled. e.g. see the following [documentation](https://github.com/dotnet/iot/blob/main/Documentation/raspi-pwm.md) for the Raspberry Pi.

``` dart
import 'package:dart_periphery/dart_periphery.dart';
import 'dart:io';

void main() {
  var pwm = PWM(0, 0);
  try {
    print(pwm.getPWMinfo());
    pwm.setPeriodNs(10000000);
    pwm.setDutyCycleNs(8000000);
    print(pwm.getPeriodNs());
    pwm.enable();
    print("Wait 20 seconds");
    sleep(Duration(seconds: 20));
    pwm.disable();
  } finally {
    pwm.dispose();
  }
}
```

### MMIO

**Memory Mapped I/O**: Turns on a led at pin 18 on a Raspberry Pi using MMIO. This direct register 
access example is derived from [elinux.org](https://elinux.org/RPi_GPIO_Code_Samples#Direct_register_access).

``` dart
import 'package:dart_periphery/dart_periphery.dart';
import 'dart:io';

const int bcm2708PeriBase = 0x3F000000; // Raspberry Pi 3
const int gpioBase = bcm2708PeriBase + 0x200000;
const int blockSize = 4 * 1024;

class MemMappedGPIO {
  MMIO mmio;
  MemMappedGPIO(this.mmio);

  // #define INP_GPIO(g) *(gpio+((g)/10)) &= ~(7<<(((g)%10)*3))
  void setPinInput(final int pin) {
    var offset = (pin ~/ 10) * 4;
    var value = mmio[offset];
    value &= (~(7 << (((pin) % 10) * 3)));
    mmio[offset] = value;
  }

  // #define OUT_GPIO(g) *(gpio+((g)/10)) |=  (1<<(((g)%10)*3))
  void setPinOutput(final int pin) {
    setPinInput(pin);
    var offset = (pin ~/ 10) * 4;
    var value = mmio[offset];
    value |= (1 << (((pin) % 10) * 3));
    mmio[offset] = value;
  }

  // #define GPIO_SET *(gpio+7) - sets   bits which are 1 ignores bits which are 0
  void setPinHigh(int pin) {
    mmio[7 * 4] = 1 << pin;
  }

  // #define GPIO_CLR *(gpio+10) - clears bits which are 1 ignores bits which are 0
  void setPinLow(int pin) {
    mmio[10 * 4] = 1 << pin;
  }

  // #define GET_GPIO(g) (*(gpio+13)&(1<<g)) - 0 if LOW, (1<<g) if HIGH
  int getPin(int pin) {
    return mmio[13 * 4] & (1 << pin);
  }
}

void main() {
  // Needs root rights and the gpioBase must be correct!
  // var mmio = MMIO(gpioBase, blockSize);
  var mmio = MMIO.advanced(0, blockSize, '/dev/gpiomem');
  var gpio = MemMappedGPIO(mmio);
  try {
    print(mmio.getMMIOinfo());
    var pin = 18;
    print('Led (pin=18) on');
    gpio.setPinOutput(pin);
    gpio.setPinHigh(pin);
    sleep(Duration(seconds: 10));
    gpio.setPinLow(pin);
    print('Led (pin=18) off');
  } finally {
    mmio.dispose();
  }
}
```

### ADC

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/hat_adc_demo.jpg "Extension hat - ADC") 

Extension hats, such as the [Grove Base Hat RaspberryPi Zero](https://wiki.seeedstudio.com/Grove_Base_Hat_for_Raspberry_Pi_Zero), add additional functionality like ADC (Analog-to-Digital Converter) support. See also complete [example](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_light_sensor_led.dart) with support for FriendlyElec [NanoHat Hub](https://wiki.friendlyelec.com/wiki/index.php/BakeBit_-_NanoHat_Hub)
and [Grove Base Hat RaspberryPi](https://www.seeedstudio.com/Grove-Base-Hat-for-Raspberry-Pi.html). 

In this demo, the LED turns on when the value of the light sensor falls below a certain threshold.

``` dart
import 'package:dart_periphery/dart_periphery.dart';
import 'dart:io';

const wait = 150;
const threshold = 100;

/// https://wiki.seeedstudio.com/Grove-Light_Sensor/ 
/// https://www.seeedstudio.com/Grove-Base-Hat-for-Raspberry-Pi.html
/// https://wiki.seeedstudio.com/Grove_Base_Hat_for_Raspberry_Pi_Zero
void main() {
  const analogPin = 0;
  const ledPin = 16;

  var hat = GroveBaseHat();
  print(hat.getFirmware());
  print(hat.getName());
  print("Analog pin: $analogPin");
  print("Led pin: $ledPin");

  var led = GPIO(ledPin, GPIOdirection.gpioDirOut);
  led.write(false);

  bool ledStatus = false;

  while (true) {
    var value = hat.readADCraw(analogPin);
    if (value < threshold) {
      if (!ledStatus) {
        ledStatus = true;
        led.write(true);
      }
    } else {
      if (ledStatus) {
        ledStatus = false;
        led.write(false);
      }
    }
    sleep(Duration(milliseconds: wait));
  }
}
```

## 🏗 Install Dart on Raspbian and Armbian

1.) Navigate to the home directory:

``` bash
cd ~
```

2.) Download the last stable Dart SDK from [archive](https://dart.dev/tools/sdk/archive) for your CPU architecture/OS and unzip it.

### arm

``` bash
wget https://storage.googleapis.com/dart-archive/channels/stable/release/3.14.0/sdk/dartsdk-linux-arm-release.zip
unzip dartsdk-linux-arm-release.zip
```

### arm64

``` bash
wget https://storage.googleapis.com/dart-archive/channels/stable/release/3.14.0/sdk/dartsdk-linux-arm64-release.zip
unzip dartsdk-linux-arm64-release.zip
```

### X64

``` bash
wget https://storage.googleapis.com/dart-archive/channels/stable/release/3.14.0/sdk/dartsdk-linux-x64-release.zip
unzip dartsdk-linux-x64-release.zip
```

### RISC-V (RV64GC)

``` bash
wget https://storage.googleapis.com/dart-archive/channels/stable/release/3.14.0/sdk/dartsdk-linux-riscv64-release.zip
unzip dartsdk-linux-riscv64-release.zip
```

3.) Move and grant the appropriate permissions to the SDK:

``` bash
sudo mv dart-sdk /opt/
sudo chmod -R +rx /opt/dart-sdk
```

4.) Add Dart SDK to the path by editing `~/.profile` and then apply the changes:

``` bash
nano ~/.profile
```

following command

``` bash
export PATH=$PATH:/opt/dart-sdk/bin
```

at the end of the file and call

``` bash
source ~/.profile
```

after editing to apply the changes.

Test the installation 

``` bash
dart --version
Dart SDK version: 3.14.0 (stable) (Wed Nov 4 16:28:39 2026 -0800) on "linux_arm64"
```

## 📚 Native libraries

**dart_periphery** includes prebuilt native c-periphery libraries for

* [Abi.linuxArm](https://api.flutter.dev/flutter/dart-ffi/Abi/linuxArm-constant.html) - [libperiphery_arm.so](https://github.com/pezi/dart_periphery/raw/main/lib/src/native/libperiphery_arm.so)
* [Abi.linuxArm64](https://api.flutter.dev/flutter/dart-ffi/Abi/linuxArm64-constant.html) - [libperiphery_arm64.so](https://github.com/pezi/dart_periphery/raw/main/lib/src/native/libperiphery_arm64.so)
* [Abi.linuxX64](https://api.flutter.dev/flutter/dart-ffi/Abi/linuxX64-constant.html) - [libperiphery_x64.so](https://github.com/pezi/dart_periphery/raw/main/lib/src/native/libperiphery_x64.so)
* [Abi.linuxRiscv64](https://api.flutter.dev/flutter/dart-ffi/Abi/linuxRiscv64-constant.html)  - [libperiphery_riscv64.so](https://github.com/pezi/dart_periphery/raw/main/lib/src/native/libperiphery_riscv64.so)

**Important hint:** **dart_periphery** includes an automatic mechanism to load the correct library. 


The additional methods described here can be used to override this default mechanism if needed.
But be aware, any of these methods to disable or change the behaviour the auto detection must be 
called before any **dart_periphery** interface is used!

``` dart
/// Sets the tmp directory for the extraction of the libperiphery.so file.
void setTempDirectory(String tmpDir)

/// Allows to load an existing libperiphery.so file from tmp directory. 
void reuseTmpFileLibrary(bool reuse)
```

``` dart
/// loads the shared library 
/// export LD_LIBRARY_PATH=/usr/local/lib:$LD_LIBRARY_PATH
useSharedLibrary(); 
```
If this method is called, **dart_periphery** loads the shared library. For this case c-periphery 
must be installed as a shared library. See the [section Shared Library](https://github.com/vsergeev/c-periphery#shared-library) for details.

To load a custom library call following method

``` dart
void setCustomLibrary(String absolutePath)
```
This method can also be helpful for a currently not supported platform.

If you want to load the library from the current directory call

``` dart
void useLocalLibrary()
```
The appropriate library can be found [here](https://github.com/pezi/dart_periphery/blob/main/lib/src/native) .

## ⏱️ Dart isolates 

Starting from version *0.9.7*, the default library handling mechanism creates a temporary library 
file, named in the format e.g. `pid_1456_libperiphery_arm.so`. The unique process ID for each isolate 
prevents repeated creation of the temporary library, avoiding crashes caused by overwriting an 
actively used library.

Library setup override methods, such as: 

```
void useSharedLibrary();
void setCustomLibrary(String absolutePath);
```

must be called separately within each isolate. This is necessary because each isolate initializes 
**dart_periphery** independently.

## 🍓 flutter-pi

**dart_periphery** works with flutter-pi, a light-weight [Flutter Engine Embedder](https://github.com/ardera/flutter-pi) for  Raspberry Pi.

### flutter-pi specific methods

``` dart
// Loads the library from the flutter-pi asset directory.
void loadLibFromFlutterAssetDir(bool load) 
```

loads the appropriate library from the flutter asset directory. This overwrites the library 
self-extraction mechanism.

* ARMv7 library: [libperiphery_arm.so](https://github.com/pezi/dart_periphery/raw/main/lib/src/native/libperiphery_arm.so) for Raspberry Pi OS 32-bit
* ARMv8 [libperiphery_arm64.so](https://github.com/pezi/dart_periphery/raw/main/lib/src/native/libperiphery_arm64.so) for Raspberry Pi OS 64-bit


These methods must be called before any **dart_periphery** interface is used! See last 
section, [native libraries](https://pub.dev/packages/dart_periphery#native-libraries) for details.


``` dart
List<String> getFlutterPiArgs();
```

returns the command line parameter list of the `flutter-pi` command. The last parameter contains 
the asset directory.

## 🔬 Tested SoC hardware

* [Raspberry Pi 3 Model B](https://www.raspberrypi.org/products/raspberry-pi-3-model-b-plus/), OS: [Raspberry Pi OS](https://www.raspberrypi.com/software/)
* [Raspberry Pi Zero 2 W](https://www.raspberrypi.com/products/raspberry-pi-zero-2-w/), OS: [Raspberry Pi OS](https://www.raspberrypi.com/software/)
* [NanoPi](https://wiki.friendlyelec.com/wiki/index.php/NanoPi_NEO) with a Allwinner H3, Quad-core 32-bit CPU, OS: [Armbian](https://www.armbian.com/nanopi-neo-core-2-lts/)
* [NanoPi M1](https://wiki.friendlyelec.com/wiki/index.php/NanoPi_M1) with a Allwinner H3, Quad-core 32-bit CPU: OS [Armbian](https://www.armbian.com/nanopi-m1/)
* [NanoPi Neo2](https://wiki.friendlyelec.com/wiki/index.php/NanoPi_NEO2) with a Allwinner H5, Quad-core 64-bit CPU, OS: [Armbian](https://www.armbian.com/nanopi-neo-2/)
* [Banana Pi BPI-M1](https://en.wikipedia.org/wiki/Banana_Pi#Banana_Pi_BPI-M1) with a Allwinner A20 Dual-core, OS: [Armbian](https://www.armbian.com/bananapi/)
* [Banana Pi BPI-F3 16GB](https://wiki.banana-pi.org/Banana_Pi_BPI-F3) with a [SpacemiT K1 8 core RISC-V](https://docs.banana-pi.org/en/BPI-F3/SpacemiT_K1), OS: [Armbian Dev](https://www.armbian.com/bananapi-f3), [Wiki](https://github.com/pezi/dart_periphery/wiki/BPI_F3) article


## 🖥 Supported devices (sensors, actuators, extensions hats and displays)

* [Air530](https://github.com/pezi/dart_periphery/blob/main/example/serial_air530.dart) GPS sensor
* [SGP30](https://github.com/pezi/dart_periphery/blob/main/example/i2c_sgp30.dart): tVOC and eCO2 Gas Sensor
* [BME280](https://github.com/pezi/dart_periphery/blob/main/example/i2c_bme280.dart): Temperature, humidity and pressure sensor.
* [BME680](https://github.com/pezi/dart_periphery/blob/main/example/i2c_bme680.dart): Temperature, humidity pressure and gas (Indoor Airy Quality) sensor.
* [SHT31](https://github.com/pezi/dart_periphery/blob/main/example/i2c_sht31.dart): Temperature and humidity sensor. 
* [SHT4x](https://github.com/pezi/dart_periphery/blob/main/example/i2c_sht4x.dart): Temperature and humidity sensor. 
* [AHT10/AHT20](https://github.com/pezi/dart_periphery/blob/main/example/i2c_ahtx0.dart)  Temperature and humidity sensor
* [CozIR](https://github.com/pezi/dart_periphery/blob/main/example/serial_cozir.dart): CO₂, temperature and humidity sensor.
* [Grove Gesture](https://github.com/pezi/dart_periphery/blob/main/example/i2c_gesture_sensor.dart): can recognize 9 basic gestures.
* [MPU-6050 Six-Axis](https://github.com/pezi/dart_periphery/blob/main/example/i2c_mpu6050.dart): (Gyro + Accelerometer) sensor.
* [Grove IMU 10DOF / MPU-9250](https://github.com/pezi/dart_periphery/blob/main/example/i2c_imu10dof.dart): nine-axis (Gyro + Accelerometer + Magnetometer) sensor with BMP280 barometer
* [MCP9808](https://github.com/pezi/dart_periphery/blob/main/example/i2c_mcp9808.dart): high accuracy temperature sensor.
* [MLX90615](https://github.com/pezi/dart_periphery/blob/main/example/i2c_mlx90615.dart): digital infrared non-contact temperature sensor.
* [PCF8591](https://github.com/pezi/dart_periphery/blob/main/example/i2c_pcf8591.dart): ADC+DAC combo 
* [SCD30](https://github.com/pezi/dart_periphery/blob/main/example/i2c_scd30.dart): CO₂, temperature and humidity sensor.
* [SI1145](https://github.com/pezi/dart_periphery/blob/main/example/i2c_si1145.dart) sunlight sensor: visible & IR light, UV index
* [TSL2591](https://github.com/pezi/dart_periphery/blob/main/example/i2c_tsl2591.dart) light sensor
* [TCS34725](https://github.com/pezi/dart_periphery/blob/main/example/i2c_tcs34725.dart) RGB color sensor: color, color temperature and illuminance
* [DS1307/DS3231](https://github.com/pezi/dart_periphery/blob/main/example/i2c_ds1307.dart) real time clock support
* [VL53L0X](https://github.com/pezi/dart_periphery/blob/main/example/i2c_vl53l0x.dart) Time-of-Flight sensor 
* [Grove Ultrasonic Ranger / HC-SR04](https://github.com/pezi/dart_periphery/blob/main/example/gpio_ultrasonic.dart) ultrasonic distance sensor
* [AT24C128](https://github.com/pezi/dart_periphery/blob/main/example/i2c_at24c128.dart) 256 KB EEPROM
* Analog [Light sensor](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_light_sensor_led.dart)
* [Button](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_button.dart)
* [Magnetic switch sensor](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_magnetic_switch.dart)
* [Magnetic hall sensor](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_magnetic_hall.dart)
* [Vibration sensor](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_vibration.dart)
* [PIR motion sensor ](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_pir_motion.dart)
* [SHT1x](https://github.com/pezi/dart_periphery/blob/main/example/gpio_sht1x.dart) (SHT10, SHT11, SHT15) temperature and humidity sensor
* [Grove 125KHz RFID Reader](https://github.com/pezi/dart_periphery/blob/main/example/serial_rfid.dart) (RDM630/RDM6300) for EM4100 tags
* [Grove Speaker](https://github.com/pezi/dart_periphery/blob/main/example/gpio_speaker.dart) with hardware PWM or GPIO square wave
* [Grove Relay](https://github.com/pezi/dart_periphery/blob/main/example/relay.dart) with 1, 2 (GPIO, extension hat) or 4 channels (I2C)
* [DHT11 / DHT22](https://github.com/pezi/dart_periphery/blob/main/example/gpio_dht.dart) temperature and humidity sensor
* [BMP085 / BMP180](https://github.com/pezi/dart_periphery/blob/main/example/i2c_bmp085.dart) barometer: temperature and pressure
* [Chirp](https://github.com/pezi/dart_periphery/blob/main/example/i2c_chirp.dart) I2C soil moisture sensor: moisture, temperature and light
* [ISL29125](https://github.com/pezi/dart_periphery/blob/main/example/i2c_isl29125.dart) RGB light sensor
* [MMA7660](https://github.com/pezi/dart_periphery/blob/main/example/i2c_mma7660.dart) 3-axis accelerometer ±1.5 g
* [Grove NFC Tag](https://github.com/pezi/dart_periphery/blob/main/example/i2c_nfc_tag.dart) M24LR64E-R: read NDEF text and URI records
* [Grove Dust Sensor](https://github.com/pezi/dart_periphery/blob/main/example/gpio_ppd42ns.dart) PPD42NS particle sensor
* Analog [Capacitive moisture sensor](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_moisture.dart)
* [Rotary angle sensor](https://github.com/pezi/dart_periphery/blob/main/example/extension_hats/hat_rotary_angle.dart)
* [SSD1306](https://github.com/pezi/dart_periphery/blob/main/example/i2c_ssd1306.dart) 128x64 pixel OLED
* [SSD1306](https://github.com/pezi/dart_periphery/blob/main/example/i2c_ssd1306_java) 128x64 pixel OLED with Java bridge for image generation
* [TM1637](https://github.com/pezi/dart_periphery/blob/main/example/gpio_tm1637.dart) Grove 4-Digit Display (7-segment)
* FriendlyElec [NanoHat Hub](https://wiki.friendlyelec.com/wiki/index.php/BakeBit_-_NanoHat_Hub)
* [Grove Base Hat RaspberryPi](https://www.seeedstudio.com/Grove-Base-Hat-for-Raspberry-Pi.html)
* [Grove Base Hat RaspberryPi Zero](https://wiki.seeedstudio.com/Grove_Base_Hat_for_Raspberry_Pi_Zero)
* [PN532](https://github.com/pezi/dart_periphery/pull/6) NFC Reader Module, Thanks to [UliPrantz](https://github.com/UliPrantz)!


## 🌡 flutter_pi_sensor_tester

![alt text](https://raw.githubusercontent.com/pezi/dart_periphery_img/main/flutter_sensor_tester.gif "Flutter Sensor Tester")

This [subproject](https://github.com/pezi/flutter_pi_sensor_tester) bases on 
[flutter-pi](https://github.com/ardera/flutter-pi) and implements a simple
Dart isolate/stream architecture designed to transfer sensor data from an isolate to the Flutter UI:

**Isolate interface**: This consists of the steps `InitTask`, `MainTask`, and `ExitTask`, along with a 
limited back channel for controlling the Dart isolate. This setup is typically used for sensor 
measurements:
* `InitTask`: Initializes the sensor.
* `MainTask`: Collects sensor data and passes it to a stream.
* `ExitTask`: Disposes of the sensor.

**Listening Mode**: Supports user-defined handling for isolate events. 
This variant remains on standby for data; once data is processed, the result is passed to the stream 
and subsequently to the Flutter UI. This model is used for actuator control, such as operating a LED.

**Support for Multiple Streams**: Enables handling of multiple data streams simultaneously.

This project is currently still beta and development is ongoing.

## 📷 dart_picam 
New project: [dart_picam](https://pub.dev/packages/dart_picam) -
 Raspberry Pi camera for Dart: photos, H.264/MP4 videos, camera information and a live RGBA frame stream (e.g. for flutter-pi) through libcamera and dart:ffi.
  


## 📋 Test matrix

[Test suite](https://github.com/pezi/dart_periphery/tree/main/test)

| Architecture  |   GPIO    | GPIO<sub>sysfs</sub> |   I2C   |   SPI   | Serial  |  MMIO   |   PWM   |     LED |
|---------------|:---------:|:--------------------:|:-------:|:-------:|:-------:|:-------:|:-------:|--------:|
| **ARM** ²     |  &#9989;  |       &#9989;        | &#9989; | &#9989; | &#9989; | &#9989; | &#9989; | &#9989; |
| **AARCH64** ³ | &#10060;⁴ |       &#9989;        | &#9989; | &#9989; | &#9989; | &#9989; | &#9989; | &#9989; |
| **X86** ⁵     |  &#9744;  |       &#9744;        | &#9744; | &#9744; | &#9744; | &#9744; | &#9744; | &#9744; |
| **X86_64** ⁵  |  &#9744;  |       &#9744;        | &#9744; | &#9744; | &#9744; | &#9744; | &#9744; | &#9744; |
| **RISC V** ⁶  |  &#9744;  |       &#9744;        | &#9989; | &#9744; | &#9744; | &#9744; | &#9744; | &#9744; |

&#9744; missing test | &#9989; test passed | &#10060; test failed

² [Raspberry Pi 3 Model B](https://www.raspberrypi.org/products/raspberry-pi-3-model-b-plus/)

³ Raspberry Pi OS (64-bit), [NanoPi Neo2](https://wiki.friendlyelec.com/wiki/index.php/NanoPi_NEO2) with a Allwinner H5, Quad-core 64-bit CPU

⁴ Fails for NanoPi, NanoPi Neo2 and Banana Pi on Armbian- same behavior like the original 
c-periphery [test program](https://github.com/vsergeev/c-periphery/blob/master/tests/test_gpio.c). This is a point of deeper investigations

⁵ no X86/X86_64 SoC for testing available

⁶ Banana Pi BPI-F3, only limited tests


## 🙏 Help wanted

* Testing **dart_periphery** on different [SoC platforms](https://www.armbian.com/download/)

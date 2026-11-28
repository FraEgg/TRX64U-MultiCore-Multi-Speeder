<p align="center"><img src="img/Multi-Speeder_Logo.png" width="320" alt="Multi-Speeder"></p>

# TRX64 C64-MS

*Deutsch weiter unten.*

The C64 core of TRX64 Ultimate for the **C64 Ultimate (C64U)** and the **Ultimate 64 Elite II (U64E-II)**, extended by the
**1541 Multi-Speeder V3 (512 KB)** in drive A: eight ROM banks, 512 KB of RAM in the drive, a 6821 PIA, bank switching with
`n@RNROM`, and the parallel cable between the user port and the drive.

The Multi-Speeder cores are by **Frank Eggen**, who also designed the 1541 Multi-Speeder hardware they emulate. The main page of the
Multi-Speeder project is [Switchless-Multi-Speeder-Project](https://github.com/FraEgg/Switchless-Multi-Speeder-Project).

These cores are based on [TRX64U MultiCore](https://github.com/Jondalar/TRX64U-MultiCore) by Jondalar: they are made for it and
run under it. The Multi-Speeder is an addition to that project's C64 core; all credit for MultiCore and the core itself goes to its
authors.

This repository holds the ready-made core, its documentation and its source code.

| Folder | Content |
|---|---|
| `cores/` | the core file `TRX64_C64-MS_<version>.cor` and its `SHA256SUMS`; the same file for C64U and U64E-II |
| `docs/` | the manual in English and German, as PDF and ODT |
| `source/` | the complete source code of the core: the TRX64-Ultimate tree with the Multi-Speeder changes |

## Download

The version of a core follows the version of TRX64U MultiCore it is made for: `0.2.1-ms1` is the first Multi-Speeder core for
MultiCore 0.2.1. The number after `ms` counts the Multi-Speeder releases for that MultiCore version.

| Version | For MultiCore | Core file (C64U and U64E-II) | SHA-256 |
|---|---|---|---|
| 0.2.1-ms1 | [0.2.1](https://github.com/Jondalar/TRX64U-MultiCore/tree/v0.2.1) | [TRX64_C64-MS_0.2.1-ms1.cor](cores/TRX64_C64-MS_0.2.1-ms1.cor) | `d02ea35798a80846ae8e8d84abebfcdfe04da15d6af826cba419831b5a330ee5` |

On the file's page, use the download button ("Download raw file"). The manual: [English PDF](docs/Multi-Speeder_C64U_U64E-II_Manual_EN.pdf),
[German PDF](docs/Multi-Speeder_C64U_U64E-II_Anleitung_DE.pdf).

## Quick start

1. The device runs TRX64U MultiCore 0.2.1 (an Elite II needs the XC7A50T FPGA, as MultiCore does).
2. Copy the `.cor` file to `/USB1/cores/` on the USB stick and start the core "TRX64 C64-MS" from the MultiCore menu.
3. Copy your 512 KB Multi-Speeder image (`C1541_29F040.BIN`) to the stick, select it in the file browser, press F3 and choose
   "Set as Multi-Speeder ROM".

The manual in `docs/` has the details. ROM images are not part of this repository; `C1541_29F040.BIN` is in the
[`rom` folder of the 1541 Multi-Speeder repository](https://github.com/FraEgg/Switchless-Multi-Speeder-Commodore-1541/tree/main/rom).

## State

Tested on an Ultimate 64 Elite II under MultiCore 0.2.1. Not yet tried on a C64 Ultimate itself.

## Licence and source

The core is free software under the GNU General Public License, version 3 or later (`LICENSE`). The Multi-Speeder additions are
Copyright (C) 2026 Frank Eggen. It is based on
[TRX64U MultiCore](https://github.com/Jondalar/TRX64U-MultiCore); the source of its C64 core is
[TRX64-Ultimate](https://github.com/Jondalar/TRX64-Ultimate) (branch `integration`, commit `8e0bf55`) with the Multi-Speeder
changes. The complete corresponding source code is in `source/`; `source/MULTI-SPEEDER.patch` shows the Multi-Speeder changes alone, as
the difference to that commit. How to build is described in `source/BUILD.md` and `source/software/trx64u/README.md`.

---

# TRX64 C64-MS (Deutsch)

Der C64-Core von TRX64 Ultimate für den **C64 Ultimate (C64U)** und den **Ultimate 64 Elite II (U64E-II)**, erweitert um den
**1541 Multi-Speeder V3 (512 KB)** im Laufwerk A: acht ROM-Bänke, 512 KB RAM im Laufwerk, eine PIA 6821, Bankumschaltung mit
`n@RNROM` und das Parallelkabel zwischen Userport und Laufwerk.

Urheber der Multi-Speeder-Cores ist **Frank Eggen**, von dem auch die nachgebildete Hardware des 1541 Multi-Speeders stammt. Die Hauptseite
des Multi-Speeder-Projekts ist [Switchless-Multi-Speeder-Project](https://github.com/FraEgg/Switchless-Multi-Speeder-Project).

Diese Cores entstehen auf Basis von [TRX64U MultiCore](https://github.com/Jondalar/TRX64U-MultiCore) von Jondalar: Sie sind dafür
gemacht und laufen darunter. Der Multi-Speeder ist eine Ergänzung zum C64-Core dieses Projekts; die Anerkennung für MultiCore und den
Core selbst gebührt dessen Autoren.

Dieses Repository enthält den fertigen Core, seine Dokumentation und seinen Quellcode.

| Ordner | Inhalt |
|---|---|
| `cores/` | die Core-Datei `TRX64_C64-MS_<Version>.cor` mit `SHA256SUMS`; dieselbe Datei für C64U und U64E-II |
| `docs/` | die Anleitung in Deutsch und Englisch, als PDF und ODT |
| `source/` | der vollständige Quellcode des Cores: der TRX64-Ultimate-Baum mit den Multi-Speeder-Änderungen |

## Download

Die Version eines Cores folgt der Version von TRX64U MultiCore, für die er gemacht ist: `0.2.1-ms1` ist der erste
Multi-Speeder-Core für MultiCore 0.2.1. Die Zahl hinter `ms` zählt die Multi-Speeder-Ausgaben zu dieser MultiCore-Version.

| Version | Für MultiCore | Core-Datei (C64U und U64E-II) | SHA-256 |
|---|---|---|---|
| 0.2.1-ms1 | [0.2.1](https://github.com/Jondalar/TRX64U-MultiCore/tree/v0.2.1) | [TRX64_C64-MS_0.2.1-ms1.cor](cores/TRX64_C64-MS_0.2.1-ms1.cor) | `d02ea35798a80846ae8e8d84abebfcdfe04da15d6af826cba419831b5a330ee5` |

Auf der Seite der Datei den Download-Knopf („Download raw file“) benutzen. Die Anleitung: [deutsches PDF](docs/Multi-Speeder_C64U_U64E-II_Anleitung_DE.pdf),
[englisches PDF](docs/Multi-Speeder_C64U_U64E-II_Manual_EN.pdf).

## Kurzanleitung

1. Auf dem Gerät läuft TRX64U MultiCore 0.2.1 (ein Elite II braucht dafür das FPGA XC7A50T).
2. Die `.cor`-Datei nach `/USB1/cores/` auf den USB-Stick kopieren und im MultiCore-Menü den Core „TRX64 C64-MS“ starten.
3. Das 512-KB-Image des Multi-Speeders (`C1541_29F040.BIN`) auf den Stick kopieren, im Dateibrowser auswählen, F3 drücken und
   „Set as Multi-Speeder ROM“ wählen.

Einzelheiten stehen in der Anleitung unter `docs/`. ROM-Images gehören nicht zu diesem Repository; `C1541_29F040.BIN` liegt im
[Ordner `rom` des 1541-Multi-Speeder-Repositorys](https://github.com/FraEgg/Switchless-Multi-Speeder-Commodore-1541/tree/main/rom).

## Stand

Erprobt auf einem Ultimate 64 Elite II unter MultiCore 0.2.1. Auf einem C64 Ultimate selbst noch nicht getestet.

## Lizenz und Quellcode

Der Core ist freie Software unter der GNU General Public License, Version 3 oder später (`LICENSE`). Die Multi-Speeder-Ergänzungen sind
Copyright (C) 2026 Frank Eggen. Er entsteht auf Basis von
[TRX64U MultiCore](https://github.com/Jondalar/TRX64U-MultiCore); der Quellcode seines C64-Cores ist
[TRX64-Ultimate](https://github.com/Jondalar/TRX64-Ultimate) (Zweig `integration`, Commit `8e0bf55`) mit den
Multi-Speeder-Änderungen. Der vollständige zugehörige Quellcode liegt in `source/`; `source/MULTI-SPEEDER.patch` zeigt allein die
Multi-Speeder-Änderungen als Unterschied zu diesem Commit. Der Bau ist in `source/BUILD.md` und `source/software/trx64u/README.md`
beschrieben (englisch).

# Kullerbunt für GeoWorks 1 – Version 1.1

Kuller, eine kleine gelbe Kugel, hüpft vom Pad und räumt bunte Steine ab, die ihr
hinterherschauen. Breakout-Spiel mit 12 Leveln als native 8086-Anwendung für
GeoWorks 1.* (Ensemble 1.2 / GeoWorks 1.28).

![Spiel](docs/kullerbunt.gif)

Bedienung: [liesmich.txt](liesmich.txt).

## Technik

- Das Fenster öffnet sich maximiert (`MSG_GEN_DISPLAY_SET_MAXIMIZED`, 0x41C2, mit
  CX=0, DX=1, BP=0 wie in MOTIF.GEO).
  Erst wenn seine Größe 9 Schritte (1/4 s) gleich geblieben ist, bauen sich die
  Steine auf. Himmel, Hügel, Steine, Pad und Tempo richten sich nach der
  Größe; ab etwa 1240 x 760 Pixeln wird alles doppelt so groß.
- Die Steine werden aus Rechtecken gezeichnet, nicht aus fertigen Bildern.
- Bewegtes wird im Speicher zusammengesetzt und mit einem `GrDrawBitmap`
  gezeichnet; nur geänderte Rechtecke, deshalb flackert nichts.
- Der BIOS-Zähler (18,2 Hz) gibt den Takt, je Zählung zwei Schritte.

| Datei | Inhalt |
|---|---|
| `app/kullerb.nasm` | das Programm |
| `app/lib_geos.inc` | Makros für Kernelaufrufe und Methoden |
| `tools/levels.txt` | die Level als Textbilder – hier lassen sich neue zeichnen |
| `tools/make_art.py` | zeichnet alle Bilder |
| `tools/pack_geo.py` | baut die GEO-Datei: Code, Menüs, Hilfe, Symbole |
| `tools/geruest.geo` | Oberflächen-Gerüst aus Kugeldrache 1.0 (ohne Code) |

## Bauen und testen

Gebraucht werden nur `nasm` und `python3`, das SDK nicht:

```sh
sh build.sh            # KULLERB.GEO
sh build.sh alles      # dazu Bilder, Level, Symbol neu (numpy, pillow)
sh tests/build_test.sh # Emulator-Test (unicorn, pillow)
```

## Stand

Geprüft in GeoWorks 1.28 unter DOSBox 0.74 mit 640x350, 640x480, 800x600 und
1024x768 in 16 Farben: Start aus dem GeoManager, Maus, Pfeiltasten, Menüs, Hilfe,
Info, Fenster verkleinern, verschieben und maximieren, Verlassen. Im Emulator-Test spielt ein Bot alle 12 Level in acht
Fenstergrößen zu Ende. Auf dem Rechner des Autors
läuft es mit dem 64K-Treiber.

## Änderungen

- 1.1: Das Fenster öffnet sich wirklich maximiert, lässt sich verkleinern und
  verschieben. In 1.0 blieb es klein und war gesperrt.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.

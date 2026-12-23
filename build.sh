#!/bin/sh
# Kullerbunt bauen -> KULLERB.GEO     Gebraucht werden nur nasm und python3.
# Bilder, Level, Tabellen und Symbol neu erzeugen: sh build.sh alles
#   (dafuer zusaetzlich die Python-Pakete numpy und pillow)
set -eu
cd "$(dirname "$0")"; mkdir -p out
if [ "${1:-}" = alles ]; then
    python3 tools/make_art.py; python3 tools/make_icon.py
    python3 tools/make_levels.py; python3 tools/make_tables.py
fi
printf '[map symbols out/k.map]\n%%include "kullerb.nasm"\n' > out/k.nasm
nasm -f bin -I app/ out/k.nasm -o out/k.bin
python3 tools/build_icon.py icon/icon_kullerb.pcx out/icon >/dev/null
python3 tools/gen_helptext.py 8a 8e out
python3 tools/pack_geo.py out/k.bin out/k.map out out/icon KULLERB.GEO

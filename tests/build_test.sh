#!/bin/sh
# Emulator-Tests: sh tests/build_test.sh   (nasm, python3 mit unicorn und pillow)
set -eu
cd "$(dirname "$0")/.."; mkdir -p out/test
printf '[map symbols out/test/g.map]\n%%include "kullerb.nasm"\n' > out/test/g.nasm
nasm -f bin -I app/ out/test/g.nasm -o out/test/g.bin
python3 tests/run_tests.py out/test/g.bin out/test/g.map out/test

#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The Multi-Speeder V3 in drive A (ms1541.vhd, pia6821.vhd, patch 0007 of tools/patches/gideon): drive_unit in GHDL with
# the self-test ROM (selftest.s), n@RNROM both ways, and - when a ROM image is given - the DOS of its banks.
# Needs ghdl, ca65 and ld65 on PATH (OSS CAD Suite, cc65).
#   run.sh                      self-test, n@RNROM forward and as the ATmega
#   run.sh fallback             n@RNROM without the buffer being cleared: it starts after the 5 s (here 100 ms, the bench's
#                               millisecond is 20 CPU cycles)
#   run.sh boot IMAGE.BIN [BANK EXPECT]   a 512 K image: bank 1 and bank 8, or the one named (1-8) with its message
#   run.sh off ROM.BIN          the Multi-Speeder off, a stock 16 K or 32 K 1541 ROM boots as before
# No ROM is in this repository: IMAGE.BIN is e.g. C1541_29F040.BIN of the Multi-Speeder, ROM.BIN a 1541 ROM.
set -e
here=$(cd "$(dirname "$0")" && pwd)
"$here/../../../../tools/gideon_sources.sh"
out=$here/build
mkdir -p "$out"
cd "$out"
# relative from here on: no path below holds a blank, whatever the checkout is called
here=..
D=../../..
G=$D/../../vendor/gideon/fpga
B=$G/ip/busses/vhdl_source; N=$G/6502n/vhdl_source; L=$G/1541/vhdl_source
out=.
O="--std=08 -fsynopsys -frelaxed"
ghdl -a $O $B/io_bus_pkg.vhd $B/mem_bus_pkg.vhd $B/endianness_pkg.vhd $B/io_bus_splitter.vhd \
  $B/mem_bus_arbiter_pri.vhd $B/mem_to_mem32.vhd \
  $N/pkg_6502_defs.vhd $N/pkg_6502_opcodes.vhd $N/pkg_6502_decode.vhd $N/alu.vhd $N/bit_cpx_cpy.vhd \
  $N/implied.vhd $N/shifter.vhd $N/data_oper.vhd $N/proc_control.vhd $N/proc_interrupt.vhd \
  $N/proc_registers.vhd $N/proc_core.vhd $N/cpu6502.vhd \
  $G/ip/memory/vhdl_source/pseudo_dpram_8x32.vhd $D/pseudo_dpram_8x32_x7.vhd \
  $G/io/sigma_delta_dac/vhdl_source/noise_generator.vhd \
  $L/c1541_pkg.vhd $L/via6522.vhd $D/pia6821.vhd $D/ms1541.vhd $L/cpu_part_1541.vhd $L/c1541_timing.vhd \
  $L/floppy_param_mem.vhd $L/floppy_mem.vhd $L/floppy_stream.vhd $L/floppy.vhd $L/floppy_sound.vhd \
  $L/drive_registers.vhd $L/c1541_drive.vhd $D/drive_mem.vhd $D/drive_unit.vhd "$here/tb_ms1541.vhd" 2>&1 | grep -v "shared variable\|\^$" || true
ghdl -e $O tb_ms1541
run() { nice -n 15 ghdl -r $O tb_ms1541 --ieee-asserts=disable "$@" 2>&1 | grep -v "^$\|std_logic_arith" | tee -a "$out/log.txt"; }
: > "$out/log.txt"

case "${1:-self}" in
self|fallback)
  ca65 -o selftest.o "$here/selftest.s"
  ld65 -C "$here/selftest.cfg" -o selftest.bin selftest.o
  cat selftest.bin selftest.bin selftest.bin selftest.bin selftest.bin selftest.bin selftest.bin selftest.bin > selftest.img
  if [ "${1:-self}" = self ]; then
    echo "--- self-test in bank 8, 2@RNROM written into the command buffer"
    run -gMODE=self -gROM_FILE=selftest.img -gBANK=7 -gPA_VALUE=195 -gEXPECT_BANK=1 -gMIN_START_US=2500 -gRUN_MS=200
    echo "--- self-test in bank 8, 3@RNROM as the ATmega firmware finds it"
    run -gMODE=self -gROM_FILE=selftest.img -gBANK=7 -gPA_VALUE=196 -gEXPECT_BANK=2 -gRUN_MS=200
    want=2
  else
    echo "--- self-test in bank 8, 2@RNROM, the buffer is not cleared"
    run -gMODE=self -gROM_FILE=selftest.img -gBANK=7 -gPA_VALUE=197 -gEXPECT_BANK=1 -gMIN_START_US=99000 -gRUN_MS=200
    want=1
  fi ;;
boot)
  [ -f "$2" ] || { echo "run.sh boot IMAGE.BIN [BANK EXPECT] (an absolute path)"; exit 1; }
  if [ -n "$3" ]; then
    run -gMODE=boot "-gROM_FILE=$2" -gBANK=$(($3 - 1)) "-gEXPECT=$4" -gRUN_MS=2000
    want=1
  else
    echo "--- bank 1"
    run -gMODE=boot "-gROM_FILE=$2" -gBANK=0 "-gEXPECT=73,CBM DOS V2.6 1541" -gRUN_MS=2000
    echo "--- bank 8"
    run -gMODE=boot "-gROM_FILE=$2" -gBANK=7 "-gEXPECT=73,DOLPHINDOS26 1541" -gRUN_MS=2000
    want=2
  fi ;;
off)
  [ -f "$2" ] || { echo "run.sh off ROM.BIN (an absolute path)"; exit 1; }
  python3 -I - "$2" image64k.bin <<'EOF'
import sys
rom = open(sys.argv[1], "rb").read()
assert len(rom) in (16384, 32768), "a 16 K or 32 K ROM is expected"
if len(rom) == 16384:
    rom = rom + rom
open(sys.argv[2], "wb").write(bytes(32768) + rom)
EOF
  run -gMODE=off -gROM_FILE=image64k.bin "-gEXPECT=73,CBM DOS V2.6 1541" -gRUN_MS=2000
  want=1 ;;
*) echo "run.sh [self|fallback|boot IMAGE.BIN [BANK EXPECT]|off ROM.BIN]"; exit 1 ;;
esac
n=$(grep -c "PASS " "$out/log.txt" || true)
if [ "$n" = "$want" ] && ! grep -q "FAIL\|:error:\|assertion failure\|simulation failed" "$out/log.txt"; then
  echo "PASS ms1541 ${1:-self} ($n of $want)"
else
  echo "FAIL ms1541 ${1:-self} ($n of $want)"; exit 1
fi

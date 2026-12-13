#!/bin/sh
# Build mandelbrot.c for MiSTeRocket with the r88 GCC toolchain.
# R88_TOOLCHAIN may point at an unpacked r88-gcc release or a local install.
set -e
cd "$(dirname "$0")"

R88_TOOLCHAIN=${R88_TOOLCHAIN:-$HOME/workspace/r88-build/install}
CC="$R88_TOOLCHAIN/bin/r88-elf-gcc"
OBJCOPY="$R88_TOOLCHAIN/bin/r88-elf-objcopy"

# float printf support is needed for the timing output
"$CC" -mboard=misterocket -O2 -DPICOLIBC_FLOAT_PRINTF_SCANF \
    -o mandelbrot.elf mandelbrot.c
"$OBJCOPY" -O binary mandelbrot.elf MANDEL.R88

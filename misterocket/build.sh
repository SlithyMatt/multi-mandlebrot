#!/bin/sh
# Build the Mandelbrot plot for MiSTeRocket two ways:
#   mandc.R88   from mandelbrot.c, with the r88 GCC toolchain
#   mandasm.R88 from mandelbrot.asm, with r88asm and the MiSTeRocket SDK
# R88_TOOLCHAIN may point at an unpacked r88-gcc release or a local install,
# and MISTEROCKET at a checkout of the MiSTeRocket repository.
set -e
cd "$(dirname "$0")"

R88_TOOLCHAIN=${R88_TOOLCHAIN:-$HOME/workspace/r88-build/install}
MISTEROCKET=${MISTEROCKET:-$HOME/workspace/misterocket}
CC="$R88_TOOLCHAIN/bin/r88-elf-gcc"
OBJCOPY="$R88_TOOLCHAIN/bin/r88-elf-objcopy"
R88ASM=${R88ASM:-$MISTEROCKET/rtl/rocket88/tools/r88asm/r88asm}

# float printf support is needed for the timing output
"$CC" -mboard=misterocket -O2 -DPICOLIBC_FLOAT_PRINTF_SCANF \
    -o mandelbrot.elf mandelbrot.c
"$OBJCOPY" -O binary mandelbrot.elf mandc.R88

"$R88ASM" -I "$MISTEROCKET/sdk" -o mandasm.R88 mandelbrot.asm

#!/bin/sh
# Build the Mandelbrot plot for MiSTeRocket:
#   mandc.R88      from mandelbrot.c, with the r88 GCC toolchain
#   mandclang.R88  from mandelbrot.c, with the r88 Clang/LLVM toolchain
#   mandasm.R88    from mandelbrot.asm, with r88asm and the MiSTeRocket SDK
#   mandelbrot.DAT a data disk for MicroPython with mandelbrot.py, and
#                  lib/mandelbrot.mpy compiled from it with mpy-cross
# R88_TOOLCHAIN may point at an unpacked r88-gcc release or a local install,
# R88_CLANG at the clang from an r88-clang release or a local LLVM build,
# MISTEROCKET at a checkout of the MiSTeRocket repository, and MICROPYTHON at
# the misterocket-port branch of the MicroPython fork, with mpy-cross built.
set -e
cd "$(dirname "$0")"

R88_TOOLCHAIN=${R88_TOOLCHAIN:-$HOME/workspace/r88-build/install}
MISTEROCKET=${MISTEROCKET:-$HOME/workspace/misterocket}
CC="$R88_TOOLCHAIN/bin/r88-elf-gcc"
OBJCOPY="$R88_TOOLCHAIN/bin/r88-elf-objcopy"
R88_CLANG=${R88_CLANG:-$HOME/workspace/r88-build/llvm/bin/clang}
R88ASM=${R88ASM:-$MISTEROCKET/rtl/rocket88/tools/r88asm/r88asm}
MICROPYTHON=${MICROPYTHON:-$HOME/workspace/micropython}
MPY_CROSS=${MPY_CROSS:-$MICROPYTHON/mpy-cross/build/mpy-cross}
# On Windows, python3 may be only a shortcut to the Microsoft Store
PYTHON=${PYTHON:-$(python3 -c '' 2>/dev/null && echo python3 || echo python)}

# float printf support is needed for the timing output
"$CC" -mboard=misterocket -O2 -DPICOLIBC_FLOAT_PRINTF_SCANF \
    -o mandelbrot.elf mandelbrot.c
"$OBJCOPY" -O binary mandelbrot.elf mandc.R88

"$R88_CLANG" --target=r88 -mboard=misterocket -O2 \
    -DPICOLIBC_FLOAT_PRINTF_SCANF -o mandelbrot-clang.elf mandelbrot.c
"$OBJCOPY" -O binary mandelbrot-clang.elf mandclang.R88

"$R88ASM" -I "$MISTEROCKET/sdk" -o mandasm.R88 mandelbrot.asm

# The port's small ints are 14 bits, and it rejects .mpy files made for others
"$MPY_CROSS" -msmall-int-bits=14 -o mandelbrot.mpy mandelbrot.py
# The .mpy goes in lib, as import would take a .py beside it instead
"$PYTHON" make_disk.py mandelbrot.DAT \
    mandelbrot.py mandelbrot.mpy=lib/mandelbrot.mpy

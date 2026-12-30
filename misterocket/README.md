# Mandelbrot Benchmark for MiSTeRocket

[MiSTeRocket](https://github.com/SlithyMatt/misterocket) is a MiSTer FPGA core
built around the [ROCKET88](https://github.com/SlithyMatt/rocket88) 8-bit CPU,
running at about 12 MHz. All the versions here draw the 32x22 plot with up to 15
iterations. Each cell is a solid square colored by its iteration count, running
from blue through green and yellow to red, with the set itself in black. The
time taken is printed below the plot.

| Version | Source | Program | Time |
| --- | --- | --- | --- |
| C (GCC) | `mandelbrot.c` | `mandc.R88` | 7.6 seconds |
| C (Clang) | `mandelbrot.c` | `mandclang.R88` | 9.38 seconds |
| Assembly | `mandelbrot.asm` | `mandasm.R88` | 2.61 seconds |
| MicroPython | `mandelbrot.py` | runs in `micropython.R88` | 126.67 seconds |

The times are from the `mremu` emulator, measured with the hardware frame counter
(about 60 Hz), so they are accurate to within about 1/60 of a second.

## Building

`build.sh` builds the three programs and the MicroPython data disk. It needs:

* the r88 GCC toolchain (`r88-elf-gcc`), from an
  [r88-backends release](https://github.com/SlithyMatt/r88-backends/releases) or
  built locally. Set `R88_TOOLCHAIN` to its directory (default
  `~/workspace/r88-build/install`).
* the r88 Clang (`clang` built with the R88 target), from an `r88-clang`
  release or built locally. Set `R88_CLANG` to it (default
  `~/workspace/r88-build/llvm/bin/clang`).
* a checkout of the MiSTeRocket repository, for `r88asm` and the SDK. Set
  `MISTEROCKET` to its directory (default `~/workspace/misterocket`).
* `mpy-cross` from the `misterocket-port` branch of the
  [MicroPython fork](https://github.com/SlithyMatt/micropython/tree/misterocket-port).
  Set `MICROPYTHON` to its directory (default `~/workspace/micropython`) and build it
  with `make -C mpy-cross` there.
* Python 3, to make the disk image.

```
./build.sh
```

`mandelbrot.DAT` is the data disk: a FAT12 image holding `mandelbrot.py` and
`lib/mandelbrot.mpy`, the same program compiled to bytecode. `make_disk.py` makes it
just big enough for the two files, about 6 KB, so it has no free space.

## Running

Copy the `.R88` files to `games/MiSTeRocket` on the MiSTer and load them from
the OSD, or run them in the emulator from the MiSTeRocket repository:

```
~/workspace/misterocket/emu/mremu mandasm.R88
```

## C Version

`mandelbrot.c` is the common C program adapted for MiSTeRocket. It uses `float`
math, which is about three times faster than `double` with the toolchain's
software floating point. It times itself with the hardware frame counter, since
the C library has no clock on this board. To print the time, it is built with
picolibc's float `printf` support (`-DPICOLIBC_FLOAT_PRINTF_SCANF`).

`build.sh` compiles it twice, with GCC (`mandc.R88`) and with Clang
(`mandclang.R88`), both at `-O2`. The two draw identical plots, but the Clang
build takes about 23% longer. See `PERFORMANCE.md` for why.

## MicroPython Version

`mandelbrot.py` runs in the
[MicroPython port for MiSTeRocket](https://github.com/SlithyMatt/micropython/tree/misterocket-port/ports/misterocket).
Copy `mandelbrot.DAT` to `games/MiSTeRocket`, choose it with **Mount Data** in the OSD,
and load `micropython.R88`. To run the source, at the prompt:

```
>>> import mandelbrot
```

To run the compiled `.mpy` instead, start from `/lib` (press Ctrl-D first if you've
already imported the source):

```
>>> import os
>>> os.chdir("/lib")
>>> import mandelbrot
```

It's kept in `lib` because `import` takes a `.py` over a `.mpy` in the same folder.

It does the same `float` math as the C version and draws an identical plot. It
draws each cell with `misterocket.text()`, since the console can't change the text
color. Those 704 calls take only about 2.5 of the 126.67 seconds; nearly all the time
goes on the floating-point math in the interpreter.

`time.ticks_ms()` wraps every 8.192 seconds in this port, so the program adds up the
time four times a row rather than subtracting a start time from an end time.

## Assembly Version

`mandelbrot.asm` uses 8.8 fixed point, like the shared 6502 code. Multiplication
uses the SDK's unsigned 16-bit `mul16`, with the signs handled around it. Because
of the fixed-point rounding, a few cells at the edge of the set come out one
color different from the C version.

## Drawing the Squares

The SDK's 8x8 font only has printable ASCII characters. So both versions replace
the font's `#` glyph in VRAM with a solid square, then print `#` in a text color
for each cell. Text color *n* uses palette entry *n* × 16 + 1, so each program
sets entries 1, 17, ... 225 to its 15 colors, leaving color 15 white for the time.

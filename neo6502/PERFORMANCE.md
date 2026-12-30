# Neo6502 Mandelbrot performance

All eight Neo6502 versions draw the same 32x22, 15-iteration plot. These are
the six built by `build.sh` and the two BASIC programs.

## Results

Times are from the Neo6502 emulator in `neo6502-firmware`, measured on
2026-12-28, except the two optimized float versions, `mancfo.neo` (C) and
`manfo.neo` (assembly), which were measured on 2026-12-29. Each program was run twice, and the two runs were
never more than 0.01 s apart.

| Program | Language | Arithmetic | Time (s) | vs. asm fixed | vs. BASIC print |
| --- | --- | --- | ---: | ---: | ---: |
| `manfo.neo` | assembly, optimized | 32-bit float, kernel Math API | **0.42** | 0.20x | 20.1x faster |
| `mancfo.neo` | C (cc65 -O), optimized | 32-bit float, kernel Math API | 0.81 | 0.38x | 10.4x faster |
| `manf.neo` | assembly | 32-bit float, kernel Math API | 1.31 | 0.62x | 6.5x faster |
| `man.neo` | assembly | 8.8 fixed point, 6502 code | 2.11 | 1.00x | 4.0x faster |
| `manc.neo` | C (cc65 -O) | 8.8 fixed point, 6502 code | 5.47 | 2.6x | 1.5x faster |
| `m2print.bsc` | NeoBASIC | 32-bit float, kernel Math API | 8.46 | 4.0x | 1.00x |
| `m2bitmap.bsc` | NeoBASIC | 32-bit float, kernel Math API | 8.70 | 4.1x | 1.03x |
| `mancf.neo` | C (cc65 -O) | 32-bit float, kernel Math API | 21.23 | 10.1x | 2.5x slower |

Each time runs from just before the screen is cleared until the last cell has
been drawn. It does not include loading the program or waiting for the
keypress at the end.

## How it was measured

- Every program was timed with the 100 Hz system timer (API group 1,
  function 1), so all eight use the same clock:
  - The BASIC programs already time themselves with `time()`.
  - In C, `clock()` reads the same timer.
  - In assembly, the timing copy reads the timer directly.
- The timing code was added to temporary copies of the programs, not to the
  files in this directory. Each copy sends its elapsed ticks to the firmware
  debug channel (group 1, function 10) when it finishes. The emulator writes
  that channel to stderr.
- The BASIC programs were tokenised with `makebasic.zip` and run with
  `neo program.dat@page exec`.

## What the numbers say

**The Math API is fastest, as long as the calls around it are cheap.**

- The three fastest programs all use the API. They beat `man` because the
  8.8 fixed-point multiply and divide are long software loops on the 6502.
  With the API, each operation becomes a few register copies plus one message
  to the firmware.
- `mancfo` and `manf` each make about 48,000 API calls. `mancfo` takes about
  17 µs per call and `manf` about 27 µs, both including drawing the screen.
- `manfo` makes about 31,600 calls, a third fewer, at about 13 µs each. Its
  register copies are absolute loads and stores, like the C, and it waits on
  the API inline. It also does more of the work on the 6502:
  - It tests for escape by comparing the bits of x²+y² with 4.0, instead of
    calling Compare. This matches Compare's tolerance.
  - It doubles x·y by adding 1 to the exponent, instead of multiplying by 2.
  - It skips the first iteration, which always gives x0 and y0.
  - It works out y0 once per row.

  That leaves 7 calls per iteration instead of 9, and the plot is identical
  to `manf`'s.
- `mancfo` keeps its values in globals and copies them into the register
  block with macros. cc65 compiles those copies to loads and stores at fixed
  addresses, so `mand_get` makes no function calls and doesn't use cc65's
  software stack. The assembly macros in `n6mathmacros.inc` instead read
  each byte's offset from zero page, store through a pointer, and save and
  restore Y around every copy. That makes them slower than the C.
- `mancf` is the slowest of all eight, at 21.23 s, though it runs the same
  algorithm as `mancfo`. It passes each `uint32_t` by value to a function for
  every operation, and cc65 puts such arguments on its software stack. That
  costs about 410 µs per call, against 17 µs in `mancfo`.

**cc65 costs about 2.6x on the integer code.** `manc` and `man` use the same
algorithm with the same rounding, and they produce identical plots.

**BASIC is the slowest.** NeoBASIC does its
arithmetic through the same Math API, so most of its 8.5 s is spent
interpreting the program. Text output (`m2print`) is about 3% faster than
drawing rectangles (`m2bitmap`).

## How far to trust the emulator

The emulator runs the 6502 at its real speed of about 6.25 MHz. But each API
call is handled by the host computer straight away, and the 6502 is not
charged any time for it. On real hardware the RP2040 has to do that work.

- The 6502-only numbers (`man`, `manc`) should match the hardware closely.
- Programs that make many API calls will run slower on hardware than shown
  here. This applies to the float programs and BASIC. The README gives
  9.11 s and 9.37 s for the BASIC programs, about 7–8% more than measured
  here (assumed to be from real hardware).
- `mancfo` and `manf` each make about 48,000 API calls, so their lead over
  `man` will shrink on hardware. To show how fast that happens: if the
  firmware took 15 µs per call, `mancfo` would take about 1.5 s and `manf`
  about 2.0 s, roughly the same as `man`. `manfo` makes fewer calls and
  would take about 0.9 s, so it should still lead. Nobody has measured that figure; it
  only shows the scale, and the real ranking needs a run on a board.

## Notes

- The BASIC versions colour each cell by `i` from 1 to 15, but the other six
  use `i-1`, from 0 to 14. Their colours are shifted by one, and the time is
  not affected.
- The float versions draw a plot that is symmetric top to bottom. The
  fixed-point versions don't quite, because of rounding in 8.8.

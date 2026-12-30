# Neo6502 Mandelbrot performance

All eight Neo6502 versions draw the same 32x22, 15-iteration plot. These are
the six built by `build.sh` and the two BASIC programs.

## Results

**Hardware** times are from a real Neo6502. The ratio columns come from them.

**Emulator** times are kept for reference. They are from the Neo6502 emulator
in `neo6502-firmware`. The six assembly and C programs were measured on
2026-12-29 from the time each prints, in one run each. The BASIC programs were
measured on 2026-12-28, in two runs each, never more than 0.01 s apart.
The hardware is slower than the emulator for every program (see
[below](#how-far-to-trust-the-emulator)).

| Program | Language | Arithmetic | Hardware (s) | Emulator (s) | vs. asm fixed | vs. BASIC print |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| `manfo.neo` | assembly, optimized | 32-bit float, kernel Math API | **0.53** | **0.42** | 0.17x | 17.5x faster |
| `mancfo.neo` | C (cc65 -O), optimized | 32-bit float, kernel Math API | 0.96 | 0.79 | 0.32x | 9.7x faster |
| `manf.neo` | assembly | 32-bit float, kernel Math API | 1.53 | 1.31 | 0.50x | 6.1x faster |
| `man.neo` | assembly | 8.8 fixed point, 6502 code | 3.03 | 2.12 | 1.00x | 3.1x faster |
| `manc.neo` | C (cc65 -O) | 8.8 fixed point, 6502 code | 7.38 | 5.47 | 2.4x | 1.3x faster |
| `m2print.bsc` | NeoBASIC | 32-bit float, kernel Math API | 9.28 | 8.46 | 3.1x | 1.00x |
| `m2bitmap.bsc` | NeoBASIC | 32-bit float, kernel Math API | 9.54 | 8.70 | 3.1x | 1.03x |
| `mancf.neo` | C (cc65 -O) | 32-bit float, kernel Math API | 22.51 | 21.23 | 7.4x | 2.4x slower |

Each time runs from just before the screen is cleared until the last cell has
been drawn. It does not include loading the program or waiting for the
keypress at the end.

## How the emulator times were measured

- Every program was timed with the 100 Hz system timer (API group 1,
  function 1), so all eight use the same clock:
  - The BASIC programs already time themselves with `time()`.
  - In C, `clock()` reads the same timer.
  - In assembly, the timing copy reads the timer directly.
- The assembly and C programs time themselves and print the result below the
  plot, so it can be read on hardware too.
- For the BASIC programs' emulator times, the timing code was added to
  temporary copies. Each copy sent its elapsed ticks to the firmware debug
  channel (group 1, function 10) when it finished. The emulator writes that
  channel to stderr.
- The BASIC programs were tokenised with `makebasic.zip` and run with
  `neo program.dat@page exec`.

## What the numbers say

This section compares the hardware times.

**The Math API is fastest, as long as the calls around it are cheap.**

- The three fastest programs all use the API. They beat `man` because the
  8.8 fixed-point multiply and divide are long software loops on the 6502.
  With the API, each operation becomes a few register copies plus one message
  to the firmware.
- `mancfo` and `manf` each make about 48,000 API calls. `mancfo` takes about
  20 µs per call and `manf` about 32 µs, both including drawing the screen.
- `manfo` makes about 31,600 calls, a third fewer, at about 17 µs each. Its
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
- `mancf` is the slowest of all eight, at 22.51 s, though it runs the same
  algorithm as `mancfo`. It passes each `uint32_t` by value to a function for
  every operation, and cc65 puts such arguments on its software stack. That
  costs about 470 µs per call, against 20 µs in `mancfo`.

**cc65 costs about 2.4x on the integer code.** `manc` and `man` use the same
algorithm with the same rounding, and they produce identical plots.

**BASIC is slow.** NeoBASIC does its
arithmetic through the same Math API, so most of its 9.3 s is spent
interpreting the program. Text output (`m2print`) is about 3% faster than
drawing rectangles (`m2bitmap`).

## How far to trust the emulator

The emulator is set to run the 6502 at about 6.25 MHz, and it handles each
API call on the host computer straight away, without charging the 6502 any
time for it. On hardware, every program is slower:

| Program | Hardware (s) | Emulator (s) | Hardware is slower by |
| --- | ---: | ---: | ---: |
| `man.neo` | 3.03 | 2.12 | 43% |
| `manc.neo` | 7.38 | 5.47 | 35% |
| `manfo.neo` | 0.53 | 0.42 | 26% |
| `mancfo.neo` | 0.96 | 0.79 | 22% |
| `manf.neo` | 1.53 | 1.31 | 17% |
| `m2bitmap.bsc` | 9.54 | 8.70 | 10% |
| `m2print.bsc` | 9.28 | 8.46 | 10% |
| `mancf.neo` | 22.51 | 21.23 | 6% |

- `man` and `manc` do their maths in 6502 code and use the API only for the
  screen, and they have the largest gaps. So the difference isn't only in the
  API calls.
- The gap for 6502 code depends on the code. `mancf` and the BASIC programs
  also spend most of their time on the 6502, but slow by only 6% to 10%.
- One known cause: the emulator charges a taken branch the same as one not
  taken (`Branch` in `core/emulator/processor/6502.def`), while a 65C02 takes
  an extra cycle. It doesn't charge for crossing a page either. This would
  affect code that spends its time in short loops, as the fixed-point multiply
  and divide do, more than other code. How much of the gap it explains hasn't
  been measured.
- For the programs that do their maths through the API, the extra time works
  out to about 3.5 µs a call for `manfo` and `mancfo`, and 4.6 µs for `manf`,
  if it is all put down to the calls.

## Notes

- The BASIC versions colour each cell by `i` from 1 to 15, but the other six
  use `i-1`, from 0 to 14. Their colours are shifted by one, and the time is
  not affected.
- The float versions draw a plot that is symmetric top to bottom. The
  fixed-point versions don't quite, because of rounding in 8.8.

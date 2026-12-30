# MiSTeRocket Mandelbrot performance

All four MiSTeRocket versions draw the same plot: 32x22 cells, up to 15
iterations. The ROCKET88 CPU runs at about 12 MHz.

## Results

Times are from the `mremu` emulator, measured on 2026-12-28, except the
Clang build, which was measured on 2026-12-30. The GCC build was run again
that day and still took 7.60 s.

| Version | Arithmetic | Time (s) | vs. assembly | vs. C |
| --- | --- | ---: | ---: | ---: |
| Assembly (`mandasm.R88`) | 8.8 fixed point | **2.61** | 1.0x | 2.9x faster |
| C (`mandc.R88`, GCC -O2) | `float`, software floating point | 7.60 | 2.9x | 1.0x |
| C (`mandclang.R88`, Clang -O2) | `float`, software floating point | 9.38 | 3.6x | 1.23x slower |
| MicroPython (`mandelbrot.py`) | `float`, single precision | 126.67 | 48.5x | 16.7x slower |

Each program times itself with the hardware frame counter, which ticks at
about 60 Hz, so the times are accurate to about 1/60 s. The timing covers
computing and drawing the plot, but not the screen setup. MicroPython was
run twice and gave 126.67 s both times; the emulator is deterministic.

Both C builds and the MicroPython version draw identical plots, with all
704 cells the same colour. Because of 8.8 rounding, a few cells at the edge of the set are
one colour different in the assembly version.

## How it was measured

- `mandc.R88`, `mandclang.R88` and `mandasm.R88` were run in
  `mremu --headless`, and the time each printed was read from a screenshot.
- `mandelbrot.py` was pasted into `micropython.R88` from the
  `misterocket-port` branch of the MicroPython fork, using
  `mremu --headless --semihost`. The program printed its time to the
  emulator's stdout.
- Headless mode doesn't pace the emulator to real time. The frame counter is
  emulated, though, so every time is in the machine's own seconds.

## GCC against Clang

The same source and options give two different programs. Clang's is slightly
smaller (32,704 bytes of code and data, against 33,210), but it is 23%
slower. `mremu --profile` counts the calls each build makes while drawing the
plot:

| Function | What it does | GCC | Clang |
| --- | --- | ---: | ---: |
| `__mulsf3` | float multiply | 14,896 | 25,863 |
| `__addsf3` | float add | 18,006 | 19,981 |
| `__subsf3` | float subtract | 5,222 | 0 |
| `__gesf2` | float compare | 4,496 | 5,200 |
| `__r88_ldf` | load a float from the stack frame | 0 | 18,587 |
| `__r88_stf` | store a float to the stack frame | 0 | 4,455 |

- Both square `x` and `y` for the escape test. After that, GCC makes one
  more multiply per iteration (`x*y`, with the `2.0f*x` done as an add),
  and Clang makes three. Clang doesn't reuse the squares for the next `x`,
  and it makes no subtract calls at all. That adds about 11,000 multiplies.
- GCC also skips the escape test on the first iteration, when `x` and `y`
  are 0. That is why it makes 4,496 compares, 704 fewer than Clang: one per
  cell.
- Clang keeps the loop's floats in the stack frame and moves each one with a
  runtime helper call, about 23,000 calls in all. GCC makes no such calls.
- Both builds link the same runtime, so each call to a soft-float routine
  costs the same in both.

## Where MicroPython's time goes

A copy of `mandelbrot.py` with the `misterocket.text()` call removed still
took **124.20 s**. So drawing the 704 cells takes about 2.5 s (about 3.5 ms
a call, as the port's README says), and about 98% of the time is the maths.

The plot does about 5,200 trips through the inner loop: about 4,700 full
iterations, plus about 500 escape tests that end a cell. At 124 s, each trip
costs about 24 ms, or roughly 290,000 CPU cycles. In this port, each
operation in `x * x + y * y > 4.0` runs through the bytecode interpreter.
Each float result is also a new object on a heap of about 12 KB. The C
version does the same single-precision work in about 7 s, including drawing.

## Notes for running it

- `time.ticks_ms()` wraps every 8.192 s in this port, because small ints are
  14 bits. Subtracting a start time from an end time gave 1.62 s for a run of
  over two minutes. `mandelbrot.py` adds up `ticks_diff` four times a row
  instead.
- The port's console can't change the text colour, so each cell is drawn
  with its own `misterocket.text()` call.

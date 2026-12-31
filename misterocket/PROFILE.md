# MiSTeRocket Mandelbrot profile

Where each of the four MiSTeRocket builds spends its time while drawing the
plot, measured on 2026-12-31 with
[rocket88-profiler](https://github.com/SlithyMatt/rocket88-profiler/tree/banked-code-profiling)
(commit `7e0b7fa`, which adds banked code). These are `mremu` emulator
measurements, not hardware measurements.

## Summary

| Version | Profiled interval (s) | Time the program prints (s) |
| --- | ---: | ---: |
| Assembly | 2.63 | 2.61 |
| C, GCC -O2 | 7.64 | 7.60 |
| C, Clang -O2 | 9.45 | 9.38 |
| MicroPython | 127.55 | 126.73 |

* **Assembly** is mostly multiplication: `mul16` takes 83% of the time.
* **C** is mostly soft-float: multiply and add/subtract take 77% with GCC and
  79% with Clang.
* **Clang** is slower than GCC because of its extra float multiplies.
* **MicroPython** spends under 9% of its time in the soft-float routines. Most
  goes to object and operator dispatch, memory management, bank switching and
  the bytecode loop.

## Why the printed times are shorter

The programs divide a frame count by 60. In this video mode `mremu` draws a
frame every 6,400 x 262 clocks at 100 MHz, which is 16.768 ms, or 59.64 frames a
second. Printed times are therefore about 0.6% short of the emulator's own
clock. All times below use that clock.

The MicroPython figure here (126.73 s) also differs slightly from the 126.67 s
in [PERFORMANCE.md](PERFORMANCE.md).

## Assembly

| Routine | Time (s) | Share | Calls |
| --- | ---: | ---: | ---: |
| `mul16` | 2.179 | 82.8% | 15,125 |
| `mand_get` | 0.194 | 7.4% | 704 |
| `fmul` | 0.156 | 5.9% | 15,125 |
| `neg_bc` | 0.043 | 1.6% | |
| `text_putc` | 0.038 | 1.5% | 726 |
| everything else | 0.022 | 0.8% | |

A faster 16-bit multiply is the one change that would matter. `fmul` only needs
bits 8 to 23 of the product.

## C: GCC and Clang

| Function | GCC (s) | GCC share | GCC calls | Clang (s) | Clang share | Clang calls |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `__mulsf3` | 3.908 | 51.1% | 14,896 | 5.810 | 61.5% | 25,863 |
| `__addsf3` and `__subsf3` | 1.962 | 25.7% | 23,228 | 1.695 | 17.9% | 19,981 |
| `main` | 0.772 | 10.1% | | 0.691 | 7.3% | |
| `__r88_sf_round` | 0.404 | 5.3% | | 0.464 | 4.9% | |
| float compares | 0.220 | 2.9% | 4,496 | 0.255 | 2.7% | 5,200 |
| int to float | 0.117 | 1.5% | | 0.117 | 1.2% | |
| `__r88_ldf` | 0 | 0% | 0 | 0.061 | 0.6% | 18,413 |
| `__r88_stf` | 0 | 0% | 0 | 0.022 | 0.2% | 4,380 |
| **total** | **7.644** | | | **9.445** | | |

`__subsf3` enters `__addsf3`, so the two share a row and a call count.

The builds are 1.80 s apart, and `__mulsf3` alone accounts for 1.90 s of
difference. The stack-frame helpers `__r88_ldf` and `__r88_stf`, which
PERFORMANCE.md also names as a cause, take only 0.08 s together.

## MicroPython

| Category | Time (s) | Share |
| --- | ---: | ---: |
| Object and operator dispatch | 42.06 | 33.0% |
| Memory management and garbage collection | 32.82 | 25.7% |
| Bank switching | 18.65 | 14.6% |
| Bytecode interpreter loop | 17.14 | 13.4% |
| Soft-float runtime | 11.19 | 8.8% |
| Console, input polling and interrupts | 4.07 | 3.2% |
| Other | 1.60 | 1.3% |

The categories group functions by name. Time is charged to the function that
executes it, not to its caller.

| Function | Time (s) | Share |
| --- | ---: | ---: |
| `gc_alloc` | 18.63 | 14.6% |
| `mp_binary_op` | 17.64 | 13.8% |
| `mp_execute_bytecode_part0` | 17.14 | 13.4% |
| `mp_obj_float_binary_op` | 11.71 | 9.2% |
| `__r88_bank_save` | 9.36 | 7.3% |
| `__mulsf3` | 7.06 | 5.5% |
| `__r88_bank_ret` | 6.76 | 5.3% |
| `gc_collect_end` | 6.68 | 5.2% |
| `gc_mark_subtree` | 5.15 | 4.0% |
| `mp_obj_get_float_maybe` | 4.04 | 3.2% |

During the plot the port makes 52,620 new float objects, runs 45 garbage
collections and saves the bank 555,705 times.

PERFORMANCE.md says about 98% of the time is the maths. That is right as a
split between computing and drawing, but little of the computing is float
arithmetic itself. Likely places to gain are allocating fewer float objects,
making `gc_alloc` cheaper, and keeping the functions on the float path in the
main bank. None of these has been tried.

## How it was measured

Each interval covers the plot and excludes screen setup. Start is included and
stop is not. Every profile was run twice with identical results.

| Version | Start | Stop | Boundaries |
| --- | --- | --- | --- |
| Assembly | `0x0006` | `0x019b` | the two `lda FRAME_L` reads |
| GCC | `0x01b9` | `0x072b` | the two `lda FRAME_L` reads |
| Clang | `0x0415` | `0x0864` | the two `lda FRAME_L` reads |
| MicroPython | `0xabb03` | `0x7a000` | first `mp_hal_ticks_ms` to first `mp_format_float` |

The MicroPython interval ends 0.04 s after the last `ticks_ms` call. Its
addresses are physical, inside code banks. The program was typed into the REPL's
paste mode through semihost input. The paste file is Ctrl-E, `mandelbrot.py`,
then Ctrl-D.

With the profiler built as its README describes:

```sh
r88-cycle-profile mandc.R88 gcc.csv --start 0x01b9 --stop 0x072b --max-frames 2000
python3 profiler/report.py mandelbrot.elf gcc.csv --out gcc-functions.csv

printf '\005' > paste.txt; cat mandelbrot.py >> paste.txt; printf '\004' >> paste.txt
r88-cycle-profile micropython.R88 mpy.csv --semihost --start 0xabb03 \
    --stop 0x7a000 --max-frames 30000 < paste.txt
python3 profiler/report.py firmware.elf mpy.csv --out mpy-functions.csv
```

`report.py` reads ELF files, so the assembly profile was grouped by the routine
labels in the `r88asm` listing instead.

Addresses change whenever a program is rebuilt differently. These belong to the
following ROMs:

| ROM | SHA-256 |
| --- | --- |
| `mandasm.R88` | `07cf2cb8755e9d9099b9ce377a20f8d65ddcfea395054917664e0499d571bb2b` |
| `mandc.R88` (GCC 16.2.1) | `cf7c8ad9949929ef9188e0660fd5c89962c5c0f9c88f6aac5231052d3f5cb22f` |
| `mandclang.R88` (Clang 23.1.8) | `52ac4f72f6893e249f0566244f70a62fb72a246c071d565581e0ca55057cb522` |
| `micropython.R88` (built 2026-12-29) | `1de99504cc7eaa845d8d7cd021f9e7b184bdfedf9888391e880eede46a1c8348` |

The emulator is MiSTeRocket v1.0-beta.5.

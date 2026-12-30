#!/bin/sh

cl65 -t neo6502 -o man.neo -l man.list neo6502-mandelbrot.asm
cl65 -t neo6502 -O -o manc.neo neo6502-mandelbrot.c
cl65 -t neo6502 -O -o mancf.neo neo6502-mandelbrot_float.c
cl65 -t neo6502 --asm-define MAND_N6API -o manf.neo -l manf.list neo6502-mandelbrot.asm
cl65 -t neo6502 -O -o mancfo.neo neo6502-mandelbrot_float_opt.c
cl65 -t neo6502 --asm-define MAND_N6API_OPT -o manfo.neo -l manfo.list neo6502-mandelbrot.asm

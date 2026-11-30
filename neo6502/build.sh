#!/bin/sh

cl65 -t neo6502 -o man.neo -l man.list neo6502-mandelbrot.asm
cl65 -t neo6502 -O -o manc.neo neo6502-mandelbrot.c

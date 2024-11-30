#!/bin/bash

EXE="zig-out/bin/os-lab2"

zig build -Dtarget=x86_64-linux-gnu -Dcpu=x86_64

valgrind --leak-check=full \
         --show-leak-kinds=all \
         --track-origins=yes \
         --verbose \
         --leak-resolution=high \
         --num-callers=15 \
         ./${EXE}

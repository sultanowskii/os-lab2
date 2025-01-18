.PHONY: clean
all:

.PHONY: clean
clean:
	rm -rf *.a *.o *.so *.elf

read_whole_with_cache.elf: src/showcase/read_whole_with_cache.c
	$(CC) $^ -Lzig-out/lib -ldio -o $@

read_whole_without_cache.elf: src/showcase/read_whole_without_cache.c
	$(CC) $^ -o $@

.PHONY: read-whole-showcase
read-whole-showcase: read_whole_with_cache.elf read_whole_without_cache.elf

read_500_with_cache.elf: src/showcase/read_500_with_cache.c
	$(CC) $^ -Lzig-out/lib -ldio -o $@

read_500_without_cache.elf: src/showcase/read_500_without_cache.c
	$(CC) $^ -o $@

.PHONY: read-500-showcase
read-500-showcase: read_500_with_cache.elf read_500_without_cache.elf

.PHONY: read-showcase
read-showcase: read-whole-showcase read-500-showcase

EXAMPLE_EXE_NAME=example
EXAMPLE_EXE_PATH=example.elf
EXAMPLE_EXE_SRC=${EXAMPLE_EXE_NAME}.c

EXAMPLE_LIB_NAME=example
EXAMPLE_LIB_SRC=src/example/${EXAMPLE_LIB_NAME}.zig
EXAMPLE_LIB_LIB=lib${EXAMPLE_LIB_NAME}
EXAMPLE_LIB_SO=${EXAMPLE_LIB_LIB}.so
EXAMPLE_LIB_LOCATION=.

.PHONY: example-lib
example-lib: src/example/example.zig
	zig build-lib -O ReleaseFast --name ${EXAMPLE_LIB_NAME} -fPIC -fcompiler-rt -lc ${EXAMPLE_LIB_SRC}
	$(CC) ${EXAMPLE_LIB_LIB}.a.o -shared -o ${EXAMPLE_LIB_SO}

.PHONY: example-bin
example-bin: ${EXAMPLE_LIB_SO} ${EXAMPLE_EXE_SRC} example-lib
	$(CC) ${EXAMPLE_EXE_SRC} -L${EXAMPLE_LIB_LOCATION} -l${EXAMPLE_LIB_NAME} -o ${EXAMPLE_EXE_PATH}

.PHONY: example
example: example-lib example-bin
	LD_LIBRARY_PATH=${EXAMPLE_LIB_LOCATION} ./${EXAMPLE_EXE_PATH}

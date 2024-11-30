all:

clean:
	rm -rf *.a *.o *.so *.elf

read-whole-showcase-with-cache: src/showcase/read_whole_with_cache.c
	gcc $^ -Lzig-out/lib -ldio -o read_whole_with_cache.elf

read-whole-showcase-without-cache: src/showcase/read_whole_without_cache.c
	gcc $^ -o read_whole_without_cache.elf

read-whole-showcase: read-whole-showcase-with-cache read-whole-showcase-without-cache

read-500-showcase-with-cache: src/showcase/read_500_with_cache.c
	gcc $^ -Lzig-out/lib -ldio -o read_500_with_cache.elf

read-500-showcase-without-cache: src/showcase/read_500_without_cache.c
	gcc $^ -o read_500_without_cache.elf

read-500-showcase: read-500-showcase-with-cache read-500-showcase-without-cache

read-showcase: read-whole-showcase read-500-showcase

example-lib: src/example/example.zig
	zig build-lib -O ReleaseFast --name example -fPIC -fcompiler-rt -lc src/example/example.zig
	gcc libexample.a.o -shared -o libexample.so

example-bin: libexample.so example.c
	gcc example.c -L. -lexample -o example.elf

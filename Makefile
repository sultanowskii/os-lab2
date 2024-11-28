clean:
	rm -rf *.a *.o *.so *.elf

lib:
	zig build-lib -O ReleaseFast --name dio -fPIC -fcompiler-rt -lc src/lib/dio.zig
	gcc libdio.a.o -shared -o libdio.so

example-lib: src/example/example.zig
	zig build-lib -O ReleaseFast --name example -fPIC -fcompiler-rt -lc src/example/example.zig
	gcc libexample.a.o -shared -o libexample.so

example-bin: libexample.so example.c
	gcc example.c -L. -lexample -o example.elf

clean:
	rm -rf *.a *.o *.so *.elf

example-lib: src/example/example.zig
	zig build-lib -O ReleaseFast --name example -fPIC -fcompiler-rt -lc src/example/example.zig
	gcc libexample.a.o -shared -o libexample.so

example-bin: libexample.so example.c
	gcc example.c -L. -lexample -o example.elf

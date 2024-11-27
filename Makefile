clean:
	rm -rf *.a *.o *.so *.elf

example-lib:
	zig build-lib -O ReleaseFast --name example -fPIC -fcompiler-rt src/example.zig
	gcc libexample.a.o -shared -o libexample.so

example-bin: example-lib
	gcc example.c -L. -lexample -o example.elf

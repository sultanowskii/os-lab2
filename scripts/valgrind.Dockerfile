FROM karek/valgrind

WORKDIR /valgrind

RUN apt update -y
RUN apt install wget -y

# Install zig
RUN wget https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz
RUN mkdir /zig
RUN tar -xf zig-linux-x86_64-0.13.0.tar.xz --strip-components=1 -C /zig
RUN rm zig-linux-x86_64-0.13.0.tar.xz
RUN ln -s /zig/zig /bin/zig

ENTRYPOINT [ "/bin/bash", "-l", "-c" ]

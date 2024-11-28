const std = @import("std");

const fcntl = @cImport({
    @cDefine("_GNU_SOURCE", "");
    @cInclude("fcntl.h");
});

pub export fn asdfg(a: i32, b: i32) i32 {
    _ = fcntl.O_DIRECT;
    return a + b + fcntl.O_DIRECT;
}

const std = @import("std");
const dio = @import("dio.zig");

const size_t = u64;
const ssize_t = i64;

pub export fn lab2_open(path: [*:0]const u8) c_int {
    return dio.openWithCStr(path) catch {
        return -1;
    };
}

pub export fn lab2_close(fd: c_int) c_int {
    dio.close(fd) catch {
        return -1;
    };
    return 0;
}

pub export fn lab2_lseek(fd: c_int, pos: u64) size_t {
    return dio.lseek(fd, pos) catch {
        return std.math.maxInt(size_t);
    };
}

pub export fn lab2_read(fd: c_int, buf: [*]u8, count: size_t) ssize_t {
    return dio.readFromPointerBuffer(fd, buf, count) catch {
        return -1;
    };
}

pub export fn lab2_write(fd: c_int, buf: [*]const u8, count: size_t) ssize_t {
    return dio.writeToPointerBuffer(fd, buf, count) catch {
        return -1;
    };
}

pub export fn lab2_fsync(fd: c_int) c_int {
    dio.fsync(fd) catch {
        return -1;
    };
    return 0;
}

pub export fn lab2_fadvise(fd: c_int, offset: ssize_t, len: ssize_t, advice: c_int) c_int {
    dio.fadvise(fd, offset, len, dio.FAdvice.fromFcntl(advice)) catch {
        return -1;
    };
    return 0;
}

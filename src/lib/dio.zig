// Dumb IO
const std = @import("std");
const files = @import("files.zig");
const caching = @import("caching.zig");

const fcntl = @cImport({
    @cDefine("_GNU_SOURCE", "");
    @cInclude("fcntl.h");
});
const unistd = @cImport({
    @cInclude("unistd.h");
});
const sysTypes = @cImport({
    @cInclude("sys/types.h");
});

const allocator = std.heap.c_allocator;
const CACHE_SIZE: usize = 32;

var CACHED_FILES: [1024]?*files.CachedFile = .{null} ** 1024;
fn getCachedFile(fd: c_int) ?*files.CachedFile {
    return CACHED_FILES[@intCast(fd)];
}

fn setCachedFile(fd: c_int, cached_file: ?*files.CachedFile) void {
    CACHED_FILES[@intCast(fd)] = cached_file;
}

pub fn open(file: []const u8) !i32 {
    const c_path = try std.posix.toPosixPath(file);
    return lab2_open(c_path);
}

pub export fn lab2_open(path: [*:0]const u8) c_int {
    const _fd = fcntl.open(path, fcntl.O_CREAT | fcntl.O_RDWR | fcntl.O_DIRECT);
    const fd: i32 = @intCast(_fd);

    if (fd == -1) {
        return fd;
    }

    const cache = caching.ClockCache.init(allocator, CACHE_SIZE) catch {
        return -2;
    };
    const file = files.File.init(allocator) catch {
        return -2;
    };
    const cached_file = files.CachedFile.init(allocator, file, cache) catch {
        return -2;
    };

    setCachedFile(fd, cached_file);
    return fd;
}

pub fn close(fd: i32) i32 {
    return lab2_close(fd);
}

pub export fn lab2_close(fd: c_int) c_int {
    const cached_file = getCachedFile(fd) orelse return 0;
    cached_file.file.deinit();
    cached_file.cache.deinit();
    cached_file.deinit();
    setCachedFile(fd, null);
    return unistd.close(fd);
}

pub fn lseek(fd: i32, pos: usize) usize {
    return lab2_lseek(fd, pos);
}

pub export fn lab2_lseek(fd: c_int, pos: u64) u64 {
    const cached_file = getCachedFile(fd) orelse return std.math.maxInt(u64);
    cached_file.file.cursor = pos;
    return pos;
}

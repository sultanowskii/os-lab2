// Dumb IO
const std = @import("std");
const files = @import("files.zig");
const caching = @import("caching.zig");
const math = @import("math.zig");
const syscalls = @import("syscalls.zig");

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
const string = @cImport({
    @cInclude("string.h");
});

const allocator = std.heap.c_allocator;
const CACHE_SIZE: usize = 128;

var CACHED_FILES: [1024]?*files.CachedFile = .{null} ** 1024;

pub const Lab2Error = error{
    InvalidFileDescriptor,
    NegativeArgument,
    NotImplemented,
};

fn getCachedFile(fd: c_int) ?*files.CachedFile {
    return CACHED_FILES[@intCast(fd)];
}

fn setCachedFile(fd: c_int, cached_file: ?*files.CachedFile) void {
    CACHED_FILES[@intCast(fd)] = cached_file;
}

fn toCStr(s: []const u8) ![:0]u8 {
    return try allocator.dupeZ(u8, s);
}

pub fn open(path: []const u8) !i32 {
    const c_path = try toCStr(path);
    defer allocator.free(c_path);
    return openWithCStr(c_path.ptr);
}

pub fn openWithCStr(path: [*:0]const u8) !i32 {
    const flags = fcntl.O_CREAT | fcntl.O_RDWR | fcntl.O_DIRECT;
    const mode: c_int = 0o644;
    const _fd = fcntl.open(path, flags, mode);
    const fd: i32 = @intCast(_fd);

    if (fd == -1) {
        return syscalls.SyscallError.Open;
    }

    const cache = try caching.ClockCache.init(allocator, CACHE_SIZE, fd);
    const cached_file = try files.CachedFile.init(allocator, cache);

    setCachedFile(fd, cached_file);
    return fd;
}

pub fn close(fd: i32) !void {
    const cached_file = getCachedFile(fd) orelse return Lab2Error.InvalidFileDescriptor;

    try cached_file.cache.flush();

    cached_file.cache.deinit();
    cached_file.deinit(allocator);
    setCachedFile(fd, null);

    const close_result = unistd.close(fd);
    if (close_result != 0) {
        return syscalls.SyscallError.Close;
    }
}

pub fn lseek(fd: i32, pos: usize) !usize {
    const cached_file = getCachedFile(fd) orelse return Lab2Error.InvalidFileDescriptor;
    cached_file.cursor = pos;
    return pos;
}

pub fn read(fd: i32, buf: []u8, count: usize) !isize {
    return readFromPointerBuffer(fd, buf.ptr, count);
}

pub fn readFromPointerBuffer(fd: i32, buf: [*]u8, count: usize) !isize {
    const cached_file = getCachedFile(fd) orelse return Lab2Error.InvalidFileDescriptor;

    var left_to_read = count;
    var buf_ptr = buf;

    while (left_to_read > 0) {
        const page_id = cached_file.cursor / caching.PAGE_SIZE;
        const frame = try cached_file.cache.getPage(page_id) orelse break;

        const start_offset_in_frame = cached_file.cursor % caching.PAGE_SIZE;
        if (frame.content_size < start_offset_in_frame) {
            break;
        }

        const max_fit_in_current_frame = frame.content_size - start_offset_in_frame;
        const to_copy = @min(left_to_read, max_fit_in_current_frame);

        frame.read(buf_ptr, start_offset_in_frame, to_copy);
        try cached_file.cache.releasePage(page_id);

        left_to_read -= to_copy;
        cached_file.cursor += to_copy;
        buf_ptr += to_copy;

        if (frame.content_size < caching.PAGE_SIZE) {
            break;
        }
    }

    return @intCast(count - left_to_read);
}

pub fn write(fd: i32, buf: []const u8, count: usize) !isize {
    return writeToPointerBuffer(fd, buf.ptr, count);
}

pub fn writeToPointerBuffer(fd: i32, buf: [*]const u8, count: usize) !isize {
    const cached_file = getCachedFile(fd) orelse return Lab2Error.InvalidFileDescriptor;

    var left_to_write = count;
    var buf_ptr = buf;

    while (left_to_write > 0) {
        const page_id = cached_file.cursor / caching.PAGE_SIZE;
        const start_offset_in_frame = cached_file.cursor % caching.PAGE_SIZE;
        const max_fit_in_current_frame = caching.PAGE_SIZE - start_offset_in_frame;
        const to_copy = @min(left_to_write, max_fit_in_current_frame);

        const frame = try cached_file.cache.getPage(page_id) orelse break;

        frame.write(buf_ptr, start_offset_in_frame, to_copy);
        try cached_file.cache.markDirty(page_id);

        try cached_file.cache.releasePage(page_id);

        left_to_write -= to_copy;
        cached_file.cursor += to_copy;
        buf_ptr += to_copy;
    }

    return @intCast(count - left_to_write);
}

pub fn fsync(fd: i32) !void {
    const cached_file = getCachedFile(fd) orelse return Lab2Error.InvalidFileDescriptor;
    try cached_file.cache.fsync();
}

pub const FAdvice = enum {
    Normal,
    Sequential,
    Random,
    Willneed,
    DontNeed,
    NoReuse,

    pub fn toFcntl(self: FAdvice) c_int {
        return switch (self) {
            FAdvice.Normal => fcntl.POSIX_FADV_NORMAL,
            FAdvice.Sequential => fcntl.POSIX_FADV_SEQUENTIAL,
            FAdvice.Random => fcntl.POSIX_FADV_RANDOM,
            FAdvice.Willneed => fcntl.POSIX_FADV_WILLNEED,
            FAdvice.DontNeed => fcntl.POSIX_FADV_DONTNEED,
            FAdvice.NoReuse => fcntl.POSIX_FADV_NOREUSE,
            else => fcntl.POSIX_FADV_NORMAL,
        };
    }

    pub fn fromFcntl(v: c_int) FAdvice {
        return switch (v) {
            fcntl.POSIX_FADV_NORMAL => FAdvice.Normal,
            fcntl.POSIX_FADV_SEQUENTIAL => FAdvice.Sequential,
            fcntl.POSIX_FADV_RANDOM => FAdvice.Random,
            fcntl.POSIX_FADV_WILLNEED => FAdvice.Willneed,
            fcntl.POSIX_FADV_DONTNEED => FAdvice.DontNeed,
            fcntl.POSIX_FADV_NOREUSE => FAdvice.NoReuse,
            else => FAdvice.Normal,
        };
    }
};

pub fn fadvise(fd: i32, offset: isize, len: isize, advice: FAdvice) !void {
    if (offset < 0 or len < 0) {
        return Lab2Error.NegativeArgument;
    }

    return switch (advice) {
        FAdvice.DontNeed => fadviseDontNeed(fd, offset, len),
        else => Lab2Error.NotImplemented,
    };
}

fn fadviseDontNeed(fd: i32, offset: isize, len: isize) !void {
    const cached_file = getCachedFile(fd) orelse return Lab2Error.InvalidFileDescriptor;
    const cache = cached_file.cache;

    const first_page_id = math.roundUp(@intCast(offset), caching.PAGE_SIZE);
    const last_page_id = math.roundDown(@intCast(offset + len), caching.PAGE_SIZE);

    for (first_page_id..last_page_id) |page_id| {
        try cache.forceEvict(page_id);
    }
}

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
const string = @cImport({
    @cInclude("string.h");
});

const size_t = u64;
const ssize_t = i64;

const allocator = std.heap.c_allocator;
const CACHE_SIZE: usize = 32;

var CACHED_FILES: [1024]?*files.CachedFile = .{null} ** 1024;

fn getCachedFile(fd: c_int) ?*files.CachedFile {
    return CACHED_FILES[@intCast(fd)];
}

fn setCachedFile(fd: c_int, cached_file: ?*files.CachedFile) void {
    CACHED_FILES[@intCast(fd)] = cached_file;
}

fn toCStr(s: []const u8) ![:0]u8 {
    return try allocator.dupeZ(u8, s);
}

pub fn open(file: []const u8) !i32 {
    const c_path = try toCStr(file);
    defer allocator.free(c_path);
    return lab2_open(c_path.ptr);
}

pub export fn lab2_open(path: [*:0]const u8) c_int {
    const flags = fcntl.O_CREAT | fcntl.O_RDWR | fcntl.O_DIRECT;
    const mode: c_int = 0o644;
    const _fd = fcntl.open(path, flags, mode);
    const fd: i32 = @intCast(_fd);

    if (fd == -1) {
        return fd;
    }

    const cache = caching.ClockCache.init(allocator, CACHE_SIZE, fd) catch {
        return -1;
    };
    const cached_file = files.CachedFile.init(allocator, cache) catch {
        return -1;
    };

    setCachedFile(fd, cached_file);
    return fd;
}

pub fn close(fd: i32) i32 {
    return lab2_close(fd);
}

pub export fn lab2_close(fd: c_int) c_int {
    const cached_file = getCachedFile(fd) orelse return 0;

    cached_file.cache.flush() catch {
        return -1;
    };

    cached_file.cache.deinit();
    cached_file.deinit(allocator);
    setCachedFile(fd, null);
    return unistd.close(fd);
}

pub fn lseek(fd: i32, pos: usize) usize {
    return lab2_lseek(fd, pos);
}

pub export fn lab2_lseek(fd: c_int, pos: u64) size_t {
    const cached_file = getCachedFile(fd) orelse return std.math.maxInt(size_t);
    cached_file.cursor = pos;
    return pos;
}

pub fn read(fd: i32, buf: []u8, count: usize) isize {
    return lab2_read(fd, buf.ptr, count);
}

pub export fn lab2_read(fd: c_int, buf: [*]u8, count: size_t) ssize_t {
    const cached_file = getCachedFile(fd) orelse return -1;

    var left_to_read = count;
    var buf_ptr = buf;

    while (left_to_read > 0) {
        const page_id = cached_file.cursor / caching.PAGE_SIZE;
        const frame = cached_file.cache.get_page(page_id) catch {
            return -1;
        } orelse break;

        const start_offset_in_frame = cached_file.cursor % caching.PAGE_SIZE;
        if (frame.content_size < start_offset_in_frame) {
            break;
        }

        const max_fit_in_current_frame = frame.content_size - start_offset_in_frame;
        const to_copy = @min(left_to_read, max_fit_in_current_frame);

        frame.read(buf_ptr, start_offset_in_frame, to_copy);
        cached_file.cache.release_page(page_id) catch {
            return -1;
        };

        left_to_read -= to_copy;
        cached_file.cursor += to_copy;
        buf_ptr += to_copy;

        if (frame.content_size < caching.PAGE_SIZE) {
            break;
        }
    }

    return @intCast(count - left_to_read);
}

pub fn write(fd: i32, buf: []const u8, count: usize) isize {
    return lab2_write(fd, buf.ptr, count);
}

pub export fn lab2_write(fd: c_int, buf: [*]const u8, count: size_t) ssize_t {
    const cached_file = getCachedFile(fd) orelse return -1;

    var left_to_write = count;
    var buf_ptr = buf;

    while (left_to_write > 0) {
        const page_id = cached_file.cursor / caching.PAGE_SIZE;
        const start_offset_in_frame = cached_file.cursor % caching.PAGE_SIZE;
        const max_fit_in_current_frame = caching.PAGE_SIZE - start_offset_in_frame;
        const to_copy = @min(left_to_write, max_fit_in_current_frame);

        const frame = cached_file.cache.get_page(page_id) catch {
            return -1;
        } orelse break;

        frame.write(buf_ptr, start_offset_in_frame, to_copy);

        cached_file.cache.mark_dirty(page_id) catch {
            return -1;
        };

        cached_file.cache.release_page(page_id) catch {
            return -1;
        };

        left_to_write -= to_copy;
        cached_file.cursor += to_copy;
        buf_ptr += to_copy;
    }

    return @intCast(count - left_to_write);
}

pub fn fsync(fd: i32) i32 {
    return lab2_fsync(fd);
}

pub export fn lab2_fsync(fd: c_int) c_int {
    const cached_file = getCachedFile(fd) orelse return -1;

    cached_file.cache.fsync() catch {
        return -1;
    };

    return 0;
}

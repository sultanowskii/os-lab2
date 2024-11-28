const std = @import("std");

const caching = @import("caching.zig");

pub const File = struct {
    cursor: usize,
    _allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) !*File {
        var file = try allocator.create(File);
        file.cursor = 0;
        file._allocator = allocator;
        return file;
    }

    pub fn deinit(self: *File) void {
        self._allocator.destroy(self);
    }
};

pub const CachedFile = struct {
    file: *File,
    cache: *caching.ClockCache,
    _allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, file: *File, cache: *caching.ClockCache) !*CachedFile {
        var cached_file = try allocator.create(CachedFile);
        cached_file.file = file;
        cached_file.cache = cache;
        cached_file._allocator = allocator;
        return cached_file;
    }

    pub fn deinit(self: *CachedFile) void {
        self._allocator.destroy(self);
    }
};

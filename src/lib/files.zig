const std = @import("std");

const caching = @import("caching.zig");

pub const CachedFile = struct {
    cursor: usize,
    cache: *caching.ClockCache,

    pub fn init(allocator: std.mem.Allocator, cache: *caching.ClockCache) !*CachedFile {
        var cached_file = try allocator.create(CachedFile);
        cached_file.cursor = 0;
        cached_file.cache = cache;
        return cached_file;
    }

    pub fn deinit(self: *CachedFile, allocator: std.mem.Allocator) void {
        allocator.destroy(self);
    }
};

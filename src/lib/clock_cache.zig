const std = @import("std");

// TODO: i32 is just for example purpose
pub const Frame = i32;

// TODO: remove
pub var DISK = [_]i32{ 10, 66, 420, 360, 1337, 431, 911, 123, 456, 0, 9000 };

pub fn read_from_disk(page_id: usize) i32 {
    return DISK[page_id];
}

pub fn write_to_disk(page_id: usize, data: i32) void {
    DISK[page_id] = data;
}

pub fn print_disk(out: std.io.AnyWriter) !void {
    try out.print("Disk:\n", .{});
    for (DISK) |v| {
        try out.print("{d}, ", .{v});
    }
    try out.print("\n", .{});
}
// =============

pub const FrameInfo = struct {
    page_id: usize,
    dirty: bool,
    pin_count: usize,
    chance: bool,

    fn print(self: FrameInfo, out: std.io.AnyWriter) !void {
        try out.print("page_id={d} dirty={} pin_count={d} chance={}", .{ self.page_id, self.dirty, self.pin_count, self.chance });
    }
};

pub const CacheError = error{
    PageNotInCache,
};

pub const ClockCache = struct {
    size: usize,
    clock_hand: usize,
    frame_infos: []FrameInfo,
    frames: []*Frame,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, size: usize) !*ClockCache {
        var cache = try allocator.create(ClockCache);

        cache.allocator = allocator;

        cache.size = size;
        cache.clock_hand = 0;
        cache.frame_infos = try allocator.alloc(FrameInfo, size);
        for (0..size) |i| {
            cache.frame_infos[i].page_id = undefined;
            cache.frame_infos[i].dirty = false;
            cache.frame_infos[i].pin_count = 0;
            cache.frame_infos[i].chance = false;
        }

        // === TODO: tmp impl ===
        cache.frames = try allocator.alloc(*Frame, size);
        for (0..size) |i| {
            cache.frames[i] = try allocator.create(Frame);
        }
        // ======================

        return cache;
    }

    pub fn deinit(self: *ClockCache) void {
        self.allocator.free(self.frame_infos);

        // === TODO: tmp impl ===
        for (self.frames) |frame| {
            self.allocator.destroy(frame);
        }
        self.allocator.free(self.frames);
        // ======================

        self.allocator.destroy(self);
    }

    pub fn print(self: ClockCache, out: std.io.AnyWriter) !void {
        try out.print("Cache\n", .{});
        for (self.frame_infos, 0..) |entry, i| {
            try entry.print(out);
            if (i == self.clock_hand) {
                try out.print(" <--", .{});
            }
            try out.print("\n", .{});
        }
    }

    fn find_frame_id_by_page_id(self: *ClockCache, page_id: usize) ?usize {
        for (self.frame_infos, 0..) |entry, i| {
            if (entry.page_id == page_id) {
                return i;
            }
        }
        return null;
    }

    pub fn mark_dirty(self: *ClockCache, page_id: usize) !void {
        if (find_frame_id_by_page_id(self, page_id)) |frame_id| {
            self.frame_infos[frame_id].dirty = true;
            return;
        }
        return CacheError.PageNotInCache;
    }

    pub fn release_page(self: *ClockCache, page_id: usize) !void {
        if (find_frame_id_by_page_id(self, page_id)) |frame_id| {
            self.frame_infos[frame_id].pin_count -= 1;
            return;
        }
        return CacheError.PageNotInCache;
    }

    pub fn get_page(self: *ClockCache, page_id: usize) *Frame {
        if (find_frame_id_by_page_id(self, page_id)) |frame_id| {
            self.frame_infos[frame_id].pin_count += 1;
            return self.frames[frame_id];
        }

        var result: ?*Frame = null;

        while (result == null) {
            var current = &self.frame_infos[self.clock_hand];

            if (current.pin_count == 0 and !current.chance) {
                if (current.dirty) {
                    // TODO: write to disk
                    write_to_disk(page_id, self.frames[self.clock_hand].*);
                }
                // TODO: read from disk
                self.frames[self.clock_hand].* = read_from_disk(page_id);

                current.page_id = page_id;
                current.dirty = false;
                current.pin_count = 1;
                current.chance = true;

                result = self.frames[self.clock_hand];
            } else if (current.pin_count == 0 and current.chance) {
                self.frame_infos[self.clock_hand].chance = false;
            }

            self.clock_hand = (self.clock_hand + 1) % self.size;
        }

        return result.?;
    }
};

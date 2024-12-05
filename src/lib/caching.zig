const std = @import("std");
const syscalls = @import("syscalls.zig");

const unistd = @cImport({
    @cInclude("unistd.h");
});

pub const PAGE_SIZE = 512;
const INVALID_PAGE_ID = std.math.maxInt(usize);

pub const CacheError = error{
    PageNotInCache,
    InvalidFrameId,
};

pub const Frame = struct {
    data: []u8,
    content_size: usize,

    fn init(allocator: std.mem.Allocator) !*Frame {
        var frame = try allocator.create(Frame);
        frame.data = try allocator.alignedAlloc(u8, PAGE_SIZE, PAGE_SIZE);
        frame.content_size = 0;
        return frame;
    }

    fn deinit(self: *Frame, allocator: std.mem.Allocator) void {
        allocator.free(self.data);
        allocator.destroy(self);
    }

    pub fn write(self: *Frame, src: [*]const u8, offset: usize, count: usize) void {
        for (0..count) |i| {
            self.data[i + offset] = src[i];
        }
        self.content_size = @max(self.content_size, offset + count);
    }

    pub fn read(self: *Frame, dest: [*]u8, offset: usize, count: usize) void {
        for (0..count) |i| {
            dest[i] = self.data[i + offset];
        }
    }
};

const FrameInfo = struct {
    page_id: usize,
    dirty: bool,
    pin_count: usize,
    chance: bool,
    frame: ?*Frame,

    fn print(self: FrameInfo, out: std.io.AnyWriter) !void {
        try out.print(
            "page_id={d} dirty={} pin_count={d} chance={}",
            .{ self.page_id, self.dirty, self.pin_count, self.chance },
        );
    }

    fn default() FrameInfo {
        return .{
            .page_id = INVALID_PAGE_ID,
            .dirty = false,
            .pin_count = 0,
            .chance = false,
            .frame = null,
        };
    }

    fn isInitialized(self: FrameInfo) bool {
        return self.page_id != INVALID_PAGE_ID;
    }

    // Opposite of 'occupy'
    fn unoccupy(self: *FrameInfo) void {
        self.dirty = false;
        self.chance = false;
        self.pin_count = 0;
        self.page_id = INVALID_PAGE_ID;
        self.frame.?.content_size = 0;
    }
};

pub const ClockCache = struct {
    size: usize,
    clock_hand: usize,
    frame_infos: []FrameInfo,
    allocator: std.mem.Allocator,
    fd: i32,
    cursor: usize,
    pages_frames: std.AutoHashMap(usize, usize),

    pub fn init(allocator: std.mem.Allocator, size: usize, fd: i32) !*ClockCache {
        var cache = try allocator.create(ClockCache);

        cache.allocator = allocator;

        cache.size = size;
        cache.clock_hand = 0;
        cache.fd = fd;
        cache.cursor = 0;
        cache.pages_frames = std.AutoHashMap(usize, usize).init(
            allocator,
        );

        cache.frame_infos = try allocator.alloc(FrameInfo, size);
        for (0..size) |i| {
            cache.frame_infos[i] = FrameInfo.default();
        }

        return cache;
    }

    pub fn deinit(self: *ClockCache) void {
        for (self.frame_infos) |frame_info| {
            if (frame_info.frame) |frame| {
                frame.deinit(self.allocator);
            }
        }
        self.allocator.free(self.frame_infos);
        self.pages_frames.deinit();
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

    fn findFrameIdByPageId(self: *ClockCache, page_id: usize) !?usize {
        return self.pages_frames.get(page_id);
    }

    pub fn markDirty(self: *ClockCache, page_id: usize) !void {
        if (try findFrameIdByPageId(self, page_id)) |frame_id| {
            self.frame_infos[frame_id].dirty = true;
            return;
        }
        return CacheError.PageNotInCache;
    }

    pub fn releasePage(self: *ClockCache, page_id: usize) !void {
        if (try findFrameIdByPageId(self, page_id)) |frame_id| {
            self.frame_infos[frame_id].pin_count -= 1;
            return;
        }
        return CacheError.PageNotInCache;
    }

    fn moveCursorToPage(self: *ClockCache, page_id: usize) !void {
        const offset = PAGE_SIZE * page_id;
        if (self.cursor == offset) {
            return;
        }

        const c_offset: isize = @intCast(offset);
        if (unistd.lseek(self.fd, c_offset, unistd.SEEK_SET) == -1) {
            return syscalls.SyscallError.LSeek;
        }
        self.cursor = offset;
    }

    fn writeToDisk(self: *ClockCache, page_id: usize, frame: *Frame) !isize {
        try self.moveCursorToPage(page_id);

        const result = unistd.write(self.fd, frame.data.ptr, PAGE_SIZE);
        if (result == -1) {
            return syscalls.SyscallError.Write;
        }
        self.cursor += @intCast(result);

        // It should only happen at the end of the file
        if (frame.content_size < PAGE_SIZE) {
            const file_size = page_id * PAGE_SIZE + frame.content_size;
            if (unistd.ftruncate(self.fd, @intCast(file_size)) == -1) {
                return syscalls.SyscallError.FTruncate;
            }
        }

        return result;
    }

    fn readFromDisk(self: *ClockCache, page_id: usize, dest: []u8) !isize {
        try self.moveCursorToPage(page_id);

        const result = unistd.read(self.fd, dest.ptr, PAGE_SIZE);
        if (result == -1) {
            return syscalls.SyscallError.Read;
        }
        self.cursor += @intCast(result);
        return result;
    }

    pub fn getPage(self: *ClockCache, page_id: usize) !?*Frame {
        if (try findFrameIdByPageId(self, page_id)) |frame_id| {
            const frame_info = &self.frame_infos[frame_id];
            frame_info.pin_count += 1;
            return frame_info.frame;
        }

        var result: ?*Frame = null;

        while (result == null) {
            var current = &self.frame_infos[self.clock_hand];

            if (current.pin_count == 0 and !current.chance) {
                if (current.dirty) {
                    _ = try self.writeToDisk(current.page_id, current.frame.?);
                }
                if (current.frame == null) {
                    current.frame = try Frame.init(self.allocator);
                }
                const read_result = try self.readFromDisk(page_id, current.frame.?.data);
                current.frame.?.content_size = @intCast(read_result);

                _ = self.pages_frames.remove(current.page_id);
                try self.pages_frames.put(page_id, self.clock_hand);
                current.page_id = page_id;
                current.dirty = false;
                current.pin_count = 1;
                current.chance = true;

                result = current.frame;
            } else if (current.pin_count == 0 and current.chance) {
                current.chance = false;
            }

            self.clock_hand = (self.clock_hand + 1) % self.size;
        }

        return result;
    }

    pub fn flush(self: *ClockCache) !void {
        for (self.frame_infos) |frame_info| {
            if (!frame_info.isInitialized()) {
                continue;
            }
            if (!frame_info.dirty) {
                continue;
            }
            if (frame_info.frame) |frame| {
                _ = try self.writeToDisk(frame_info.page_id, frame);
            }
        }
    }

    pub fn fsync(self: *ClockCache) !void {
        for (self.frame_infos, 0..) |frame_info, i| {
            if (!frame_info.isInitialized()) {
                continue;
            }
            if (frame_info.frame) |frame| {
                const read_result = try self.readFromDisk(frame_info.page_id, frame.data);
                frame.content_size = @intCast(read_result);
                self.frame_infos[i].dirty = false;
            }
        }
    }

    pub fn forceEvict(self: *ClockCache, page_id: usize) !void {
        if (try findFrameIdByPageId(self, page_id)) |frame_id| {
            var frameInfo = &self.frame_infos[frame_id];
            if (frameInfo.dirty) {
                _ = try self.writeToDisk(frameInfo.page_id, frameInfo.frame.?);
            }
            frameInfo.unoccupy();
            _ = self.pages_frames.remove(page_id);
        }
    }
};

const std = @import("std");

const clock_cache = @import("clock_cache.zig");

fn readUnsigned(in: std.io.AnyReader) !usize {
    var input: [1024]u8 = undefined;
    const length = try in.read(&input);
    const trimmed = std.mem.trimRight(u8, input[0..length], "\n");
    return std.fmt.parseUnsigned(usize, trimmed, 10);
}

fn readSigned(in: std.io.AnyReader) !i32 {
    var input: [1024]u8 = undefined;
    const length = try in.read(&input);
    const trimmed = std.mem.trimRight(u8, input[0..length], "\n");
    return std.fmt.parseInt(i32, trimmed, 10);
}

pub fn main() !void {
    const allocator = std.heap.c_allocator;
    const stdin = std.io.getStdIn().reader().any();
    const stdout = std.io.getStdOut().writer().any();

    const size = 4;

    var cache = try clock_cache.ClockCache.init(allocator, size);
    defer cache.deinit();

    var input: [1024]u8 = undefined;

    while (true) {
        try cache.print(stdout);
        try clock_cache.print_disk(stdout);

        try stdout.print("r/w?\n> ", .{});
        _ = try stdin.read(&input);

        const toWrite = input[0] == 'w';

        try stdout.print("page ID:\n", .{});
        const page_id = try readUnsigned(stdin);

        if (toWrite) {
            try stdout.print("value:\n", .{});
            const value = try readSigned(stdin);
            const frame = cache.get_page(page_id);
            frame.* = value;
            try cache.mark_dirty(page_id);
            try cache.release_page(page_id);
        } else {
            const result = cache.get_page(page_id);
            try cache.release_page(page_id);
            try stdout.print("Data: {d}\n", .{result.*});
        }
    }
}

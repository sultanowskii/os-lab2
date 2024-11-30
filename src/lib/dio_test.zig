const std = @import("std");
const testing = std.testing;
const dio = @import("dio.zig");

var gpa = std.heap.GeneralPurposeAllocator(.{}){};
const allocator = gpa.allocator();

test "empty file fsyncs into non-empty" {
    var tmpdir = std.testing.tmpDir(.{});
    defer tmpdir.cleanup();

    const file = "file.txt";
    const new_content = "asdf!";

    const original_data: [1024]u8 = .{' '} ** 1024;
    var data: [1024]u8 = .{' '} ** 1024;

    try tmpdir.dir.writeFile(.{
        .sub_path = file,
        .data = "",
    });

    const dirpath = try tmpdir.dir.realpathAlloc(allocator, ".");
    defer allocator.free(dirpath);

    const filepath = try std.fs.path.join(allocator, &.{ dirpath, file });
    defer allocator.free(filepath);

    const fd = try dio.open(filepath);
    try testing.expectEqual(3, fd);

    const read_result = dio.read(fd, data[0..], new_content.len);
    try testing.expectEqual(0, read_result);

    try testing.expectEqualDeep(original_data[0..new_content.len], data[0..new_content.len]);

    try tmpdir.dir.writeFile(.{
        .sub_path = file,
        .data = new_content,
    });

    const fsync_result = dio.fsync(fd);
    try testing.expectEqual(0, fsync_result);

    const second_read_result = dio.read(fd, data[0..], new_content.len);
    const iNewContentLength: isize = @intCast(new_content.len);
    try testing.expectEqual(iNewContentLength, second_read_result);

    try testing.expectEqualDeep(new_content[0..new_content.len], data[0..new_content.len]);

    const close_result = dio.close(fd);
    try testing.expectEqual(0, close_result);
}

test "reads a large file" {
    var tmpdir = std.testing.tmpDir(.{});
    defer tmpdir.cleanup();

    const file = "file.txt";
    const size = 1024 * 1024;
    const content = "a" ** size;

    var data: [size]u8 = .{' '} ** size;

    try tmpdir.dir.writeFile(.{
        .sub_path = file,
        .data = content,
    });

    const dirpath = try tmpdir.dir.realpathAlloc(allocator, ".");
    defer allocator.free(dirpath);

    const filepath = try std.fs.path.join(allocator, &.{ dirpath, file });
    defer allocator.free(filepath);

    const fd = try dio.open(filepath);
    try testing.expectEqual(3, fd);

    const read_result = dio.read(fd, data[0..], size);
    try testing.expectEqual(size, read_result);

    try testing.expectEqualDeep(content[0..size], data[0..size]);

    const close_result = dio.close(fd);
    try testing.expectEqual(0, close_result);
}

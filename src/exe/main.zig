const std = @import("std");
const dio = @import("dio");

pub fn main() !void {
    const stdout = std.io.getStdOut().writer().any();
    var data: [1024]u8 = undefined;

    const file = try dio.open("samples/a.txt");
    try stdout.print("open() returned {d}\n", .{file});

    const to_read = 12;

    const read_result = try dio.read(file, data[0..], to_read);
    try stdout.print("read(12) returned {d}\n", .{read_result});

    try dio.fsync(file);
    try stdout.print("fsync() succeeded\n", .{});

    try stdout.print("data: '{s}'\n", .{data[0..to_read]});

    const lseek_result = try dio.lseek(file, 0);
    try stdout.print("lseek(0) returned {d}\n", .{lseek_result});

    const text = "b";
    const to_write = text.len;

    const write_result = try dio.write(file, text, to_write);
    try stdout.print("write('{s}') returned {d}\n", .{ text, write_result });

    try dio.fadvise(file, 0, 512, dio.FAdvice.DontNeed);
    try stdout.print("fadvise(0, 512, DONTNEED) succeeded\n", .{});

    try dio.close(file);
    try stdout.print("close() succeeded\n", .{});
}

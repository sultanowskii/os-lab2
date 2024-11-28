const std = @import("std");
const example = @import("example.zig");

const expectEqual = std.testing.expectEqual;

test "example works properly" {
    try expectEqual(example.asdfg(3, 7), 10);
}

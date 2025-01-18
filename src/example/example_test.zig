const std = @import("std");
const example = @import("example.zig");

const expectEqual = std.testing.expectEqual;

test "example works properly" {
    try expectEqual(10, example.addTwoNumbers(3, 7));
}

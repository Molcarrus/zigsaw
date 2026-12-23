//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;

pub const value = @import("model/value.zig");
pub const kinds = @import("model/kinds.zig");
const Shape = kinds.Shape;
const BlockKind = kinds.BlockKind;

/// This is a documentation comment to explain the `printAnotherMessage` function below.
///
/// Accepting an `Io.Writer` instance is a handy way to write reusable code.
pub fn printAnotherMessage(writer: *Io.Writer) Io.Writer.Error!void {
    try writer.print("Run `zig build test` to run the tests.\n", .{});
}

pub fn add(a: i32, b: i32) i32 {
    return a + b;
}

test "basic add functionality" {
    try std.testing.expect(add(3, 7) == 10);
}

test {
    std.testing.refAllDecls(@This());
}

test "metadata table builds" {
    try std.testing.expectEqual(Shape.c_block, BlockKind.repeat.info().shape);
}

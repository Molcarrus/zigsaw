//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;

pub const value = @import("model/value.zig");
pub const kinds = @import("model/kinds.zig");
pub const block = @import("model/block.zig");
pub const workspace = @import("model/workspace.zig");
pub const validate = @import("model/validate.zig");
pub const layout = @import("view/layout.zig");
pub const metrics = @import("view/metrics.zig");
pub const hit = @import("view/hit.zig");
const Shape = kinds.Shape;
const BlockKind = kinds.BlockKind;
const Block = block.Block;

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

test "init fills slot defaults" {
    var b = Block.init(.move, .{});
    try std.testing.expectEqual(@as(usize, 1), b.usedInputs().len);
    try std.testing.expectEqual(@as(f64, 10), b.inputs[0].literal.number);
    try std.testing.expectEqual(@as(usize, 0), b.usedBodies().len);
}

test {
    _ = @import("model/tests.zig");
}

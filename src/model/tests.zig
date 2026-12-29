const std = @import("std");
const t = std.testing;

const kinds = @import("kinds.zig");
const block = @import("block.zig");
const Workspace = @import("workspace.zig").Workspace;
const validate = @import("validate.zig").validate;
const BlockId = block.BlockId;

test "chain and detach" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const a = try ws.create(.move, .{});
    const b = try ws.create(.move, .{});
    const c = try ws.create(.turn, .{});
    ws.attach(b, .{ .parent = a, .link = .next });
    ws.attach(c, .{ .parent = b, .link = .next });
    try validate(&ws);
    try t.expectEqual(@as(usize, 1), ws.roots.items.len);

    ws.detach(b, .{ .x = 100 });
    try validate(&ws);
    try t.expectEqual(BlockId.none, ws.get(a).next);
    try t.expectEqual(c, ws.get(b).next);
}

test "insert splices into the middle" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const a = try ws.create(.move, .{});
    const b = try ws.create(.move, .{});
    const x = try ws.create(.turn, .{});
    ws.attach(b, .{ .parent = a, .link = .next });
    ws.attach(x, .{ .parent = a, .link = .next });
    try validate(&ws);
    try t.expectEqual(x, ws.get(a).next);
    try t.expectEqual(b, ws.get(x).next);
}

test "reporter out of a slot restores the literal" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const mv = try ws.create(.move, .{});
    const sum = try ws.create(.add, .{});
    ws.attach(sum, .{ .parent = mv, .link = .{ .input = 0 } });
    ws.detach(sum, .{});
    try validate(&ws);
    try t.expectEqual(@as(f64, 10), ws.get(mv).inputs[0].literal.number);
}

test "occupied input bumps the old reporter" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const mv = try ws.create(.move, .{});
    const r1 = try ws.create(.add, .{});
    const r2 = try ws.create(.add, .{});
    ws.attach(r1, .{ .parent = mv, .link = .{ .input = 0 } });
    ws.attach(r2, .{ .parent = mv, .link = .{ .input = 0 } });
    try validate(&ws);
    try t.expect(ws.get(r1).link == .root);
}

test "boolean reporter can't go into a number slot" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const mv = try ws.create(.move, .{});
    const gt = try ws.create(.greater_than, .{});
    try t.expect(!ws.canAttach(gt, .{ .parent = mv, .link = .{ .input = 0 } }));
}

test "c_block can't go into its own body" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const rep = try ws.create(.repeat, .{});
    try t.expect(!ws.canAttach(rep, .{ .parent = rep, .link = .{ .body = 0 } }));
}

test "destroy heals the stack" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const a = try ws.create(.move, .{});
    const b = try ws.create(.move, .{});
    const c = try ws.create(.move, .{});
    ws.attach(b, .{ .parent = a, .link = .next });
    ws.attach(c, .{ .parent = b, .link = .next });
    ws.destroy(b);
    try validate(&ws);
    try t.expectEqual(c, ws.get(a).next);
}

test "freed index is reused" {
    var ws = Workspace.init(t.allocator);
    defer ws.deinit();
    const a = try ws.create(.move, .{});
    ws.destroy(a);
    const b = try ws.create(.turn, .{});
    try t.expectEqual(a.index(), b.index());
    try validate(&ws);
}

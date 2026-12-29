const std = @import("std");

const block = @import("block.zig");
const BlockId = block.BlockId;
const Link = block.Link;
const Workspace = @import("workspace.zig").Workspace;

pub const Error = error{InvariantViolated} || std.mem.Allocator.Error;

fn fail(comptime fmt: []const u8, args: anytype) error{InvariantViolated} {
    std.debug.print("invariant violated: " ++ fmt ++ "\n", args);
    return error.InvariantViolated;
}

pub fn validate(ws: *const Workspace) Error!void {
    const n = ws.blocks.items.len;
    const refs = try ws.gpa.alloc(u32, n);
    defer ws.gpa.free(refs);
    @memset(refs, 0);

    if (ws.roots.capacity < n or ws.free.capacity < n)
        return fail("roots/free capacity below block count", .{});

    for (ws.roots.items) |id| {
        if (id == .none or id.index() >= n) return fail("bad root id", .{});
        const b = &ws.blocks.items[id.index()];
        if (!b.alive) return fail("root {d} is dead", .{id.index()});
        if (b.link != .root or b.parent != .none) return fail("root {d} has a parent", .{id.index()});
        refs[id.index()] += 1;
    }

    var dead: usize = 0;
    for (ws.blocks.items, 0..) |*b, i| {
        if (!b.alive) {
            dead += 1;
            continue;
        }
        const info = b.kind.info();
        const self: BlockId = .fromIndex(@intCast(i));

        for (b.inputs[info.inputs.len..]) |slot| {
            if (slot.block != .none) return fail("block {d} uses an undefined input", .{i});
        }
        for (b.bodies[info.bodies..]) |head| {
            if (head != .none) return fail("block {d} uses an undefined body", .{i});
        }
        if (b.next != .none and info.shape == .reporter)
            return fail("reporter {d} has a next", .{i});

        try checkChild(ws, refs, self, b.next, .next);
        for (b.bodies[0..info.bodies], 0..) |head, k|
            try checkChild(ws, refs, self, head, .{ .body = @intCast(k) });
        for (b.inputs[0..info.inputs.len], 0..) |slot, k|
            try checkChild(ws, refs, self, slot.block, .{ .input = @intCast(k) });
    }

    for (ws.blocks.items, 0..) |*b, i| {
        if (!b.alive) continue;
        if (refs[i] != 1) return fail("block {d} referenced {d} times (want 1)", .{ i, refs[i] });
        var cur: BlockId = .fromIndex(@intCast(i));
        var steps: usize = 0;
        while (ws.blocks.items[cur.index()].parent != .none) : (steps += 1) {
            if (steps > n) return fail("cycle above block {d}", .{i});
            cur = ws.blocks.items[cur.index()].parent;
        }
    }

    if (dead != ws.free.items.len)
        return fail("{d} dead blocks but {d} free entries", .{ dead, ws.free.items.len });
    for (ws.free.items) |i| {
        if (ws.blocks.items[i].alive) return fail("free index {d} is alive", .{i});
    }
}

fn checkChild(ws: *const Workspace, refs: []u32, parent: BlockId, child: BlockId, link: Link) Error!void {
    if (child == .none) return;
    if (child.index() >= ws.blocks.items.len) return fail("child id out of range", .{});
    const c = &ws.blocks.items[child.index()];
    if (!c.alive) return fail("block {d} points at dead block {d}", .{ parent.index(), child.index() });
    if (c.parent != parent or !std.meta.eql(c.link, link))
        return fail("block {d} doesn't point back at parent {d}", .{ child.index(), parent.index() });

    const p = ws.blocks.items[parent.index()].kind.info();
    const ci = c.kind.info();
    switch (link) {
        .root => unreachable,
        .next, .body => if (!ci.shape.isStackable())
            return fail("non-stackable block {d} in a stack", .{child.index()}),
        .input => |k| {
            if (ci.shape != .reporter) return fail("non-reporter {d} in an input", .{child.index()});
            if (!p.inputs[k].ty.accepts(ci.output.?))
                return fail("type mismatch in input {d} of block {d}", .{ k, parent.index() });
        },
    }
    refs[child.index()] += 1;
}

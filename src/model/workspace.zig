const std = @import("std");
const Allocator = std.mem.Allocator;

const kinds = @import("kinds.zig");
const block = @import("block.zig");
const BlockKind = kinds.BlockKind;
const Block = block.Block;
const BlockId = block.BlockId;
const Link = block.Link;
const Vec2 = block.Vec2;

pub const Target = struct {
    parent: BlockId,
    link: Link,
};

pub const Workspace = struct {
    gpa: Allocator,
    blocks: std.ArrayList(Block) = .empty,
    free: std.ArrayList(u32) = .empty,
    roots: std.ArrayList(BlockId) = .empty,

    pub fn init(gpa: Allocator) Workspace {
        return .{ .gpa = gpa };
    }

    pub fn deinit(ws: *Workspace) void {
        ws.blocks.deinit(ws.gpa);
        ws.free.deinit(ws.gpa);
        ws.roots.deinit(ws.gpa);
        ws.* = undefined;
    }

    pub fn get(ws: *Workspace, id: BlockId) *Block {
        const b = &ws.blocks.items[id.index()];
        std.debug.assert(b.alive);
        return b;
    }

    pub fn getConst(ws: *const Workspace, id: BlockId) *const Block {
        const b = &ws.blocks.items[id.index()];
        std.debug.assert(b.alive);
        return b;
    }

    pub fn create(ws: *Workspace, kind: BlockKind, pos: Vec2) Allocator.Error!BlockId {
        if (ws.free.items.len == 0) {
            const new_len = ws.blocks.items.len + 1;
            try ws.blocks.ensureUnusedCapacity(ws.gpa, 1);
            try ws.roots.ensureTotalCapacity(ws.gpa, new_len);
            try ws.free.ensureTotalCapacity(ws.gpa, new_len);
        }

        const id: BlockId = if (ws.free.pop()) |i|
            .fromIndex(i)
        else blk: {
            ws.blocks.appendAssumeCapacity(undefined);
            break :blk .fromIndex(@intCast(ws.blocks.items.len - 1));
        };

        ws.blocks.items[id.index()] = Block.init(kind, pos);
        ws.roots.appendAssumeCapacity(id);

        return id;
    }

    fn linkField(ws: *Workspace, target: Target) *BlockId {
        const p = ws.get(target.parent);
        return switch (target.link) {
            .root => unreachable,
            .next => &p.next,
            .body => |n| &p.bodies[n],
            .input => |n| &p.inputs[n].block,
        };
    }

    pub fn lastInStack(ws: *const Workspace, id: BlockId) BlockId {
        var cur = id;
        while (true) {
            const n = ws.getConst(cur).next;
            if (n == .none) return cur;
            cur = n;
        }
    }

    pub fn rootOf(ws: *const Workspace, id: BlockId) BlockId {
        var cur = id;
        while (true) {
            const p = ws.getConst(cur).parent;
            if (p == .none) return cur;
            cur = p;
        }
    }

    pub fn isInside(ws: *const Workspace, inner: BlockId, outer: BlockId) bool {
        var cur = inner;
        while (cur != .none) : (cur = ws.getConst(cur).parent) {
            if (cur == outer) return true;
        }
        return false;
    }

    fn removeRoot(ws: *Workspace, id: BlockId) void {
        const i = std.mem.indexOfScalar(BlockId, ws.roots.items, id) orelse unreachable;
        _ = ws.roots.orderedRemove(i);
    }

    pub fn bringToFront(ws: *Workspace, id: BlockId) void {
        ws.removeRoot(id);
        ws.roots.appendAssumeCapacity(id);
    }

    fn unlink(ws: *Workspace, id: BlockId) void {
        const b = ws.get(id);
        std.debug.assert(b.link != .root);
        ws.linkField(.{ .parent = b.parent, .link = b.link }).* = .none;
        b.parent = .none;
        b.link = .root;
    }

    pub fn detach(ws: *Workspace, id: BlockId, pos: Vec2) void {
        if (ws.getConst(id).link != .root) {
            ws.unlink(id);
            ws.roots.appendAssumeCapacity(id);
        }
        ws.get(id).pos = pos;
    }

    pub fn canAttach(ws: *const Workspace, moving: BlockId, target: Target) bool {
        if (ws.isInside(target.parent, moving)) return false;

        const m = ws.getConst(moving).kind.info();
        const p = ws.getConst(target.parent).kind.info();

        return switch (target.link) {
            .root => false,
            .next => m.shape.isStackable() and p.shape != .reporter,
            .body => |n| m.shape.isStackable() and n < p.bodies,
            .input => |n| m.shape == .reporter and n < p.inputs.len and p.inputs[n].ty.accepts(m.output.?),
        };
    }

    pub fn attach(ws: *Workspace, moving: BlockId, target: Target) void {
        std.debug.assert(ws.canAttach(moving, target));

        if (ws.getConst(moving).link == .root) ws.removeRoot(moving) else ws.unlink(moving);

        const field = ws.linkField(target);
        const old = field.*;
        field.* = moving;
        const m = ws.get(moving);
        m.parent = target.parent;
        m.link = target.link;

        if (old == .none) return;
        switch (target.link) {
            .root => unreachable,
            .next, .body => {
                const last = ws.lastInStack(moving);
                ws.get(last).next = old;
                const o = ws.get(old);
                o.parent = last;
                o.link = .next;
            },
            .input => {
                const base = ws.getConst(ws.rootOf(target.parent)).pos;
                const o = ws.get(old);
                o.parent = .none;
                o.link = .root;
                o.pos = .{ .x = base.x + 20, .y = base.y + 20 };
                ws.roots.appendAssumeCapacity(old);
            },
        }
    }

    pub fn destroyStack(ws: *Workspace, id: BlockId) void {
        if (ws.getConst(id).link == .root) ws.removeRoot(id) else ws.unlink(id);
        ws.freeTree(id);
    }

    pub fn destroy(ws: *Workspace, id: BlockId) void {
        const b = ws.getConst(id).*;
        if (b.next != .none) ws.detach(b.next, b.pos);
        ws.destroyStack(id);
        if (b.next == .none) return;
        switch (b.link) {
            .root => {},
            .next, .body => ws.attach(b.next, .{ .parent = b.parent, .link = b.link }),
            .input => unreachable,
        }
    }

    fn freeTree(ws: *Workspace, id: BlockId) void {
        var cur = id;
        while (cur != .none) {
            const b = ws.get(cur);
            for (b.usedInputs()) |slot| {
                if (slot.block != .none) ws.freeTree(slot.block);
            }
            for (b.usedBodies()) |head| {
                if (head != .none) ws.freeTree(head);
            }
            const next = b.next;
            b.alive = false;

            ws.free.appendAssumeCapacity(cur.index());

            cur = next;
        }
    }
};

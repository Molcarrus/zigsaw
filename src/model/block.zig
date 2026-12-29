const std = @import("std");

const value = @import("value.zig");
const kinds = @import("kinds.zig");
const Literal = value.Literal;
const BlockKind = kinds.BlockKind;

pub const BlockId = enum(u32) {
    none = std.math.maxInt(u32),
    _,

    pub fn fromIndex(i: u32) BlockId {
        std.debug.assert(i != @backingInt(BlockId.none));
        return @fromBackingInt(@intCast(i));
    }

    pub fn index(id: BlockId) u32 {
        std.debug.assert(id != .none);
        return @backingInt(id);
    }
};

pub const Vec2 = struct { x: f32 = 0, y: f32 = 0 };

pub const Link = union(enum) {
    root,
    next,
    body: u8,
    input: u8,
};

pub const Slot = struct {
    literal: Literal,
    block: BlockId = .none,
};

pub const Block = struct {
    kind: BlockKind,
    alive: bool = true,
    pos: Vec2 = .{},
    parent: BlockId = .none,
    link: Link = .root,
    next: BlockId = .none,
    inputs: [kinds.max_inputs]Slot,
    bodies: [kinds.max_bodies]BlockId = @splat(.none),

    pub fn init(kind: BlockKind, pos: Vec2) Block {
        var inputs: [kinds.max_inputs]Slot = @splat(.{ .literal = .{ .number = 0 } });
        for (kind.info().inputs, 0..) |def, i| inputs[i] = .{ .literal = def.default };

        return .{ .kind = kind, .pos = pos, .inputs = inputs };
    }

    pub fn usedInputs(b: *Block) []Slot {
        return b.inputs[0..b.kind.info().inputs.len];
    }

    pub fn usedBodies(b: *Block) []BlockId {
        return b.bodies[0..b.kind.info().bodies];
    }
};

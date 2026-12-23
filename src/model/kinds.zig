const std = @import("std");

const value = @import("value.zig");
const ValueType = value.ValueType;
const Literal = value.Literal;

pub const max_inputs = 4;
pub const max_bodies = 2;

pub const Shape = enum {
    hat,
    statement,
    c_block,
    reporter,

    pub fn isStackable(s: Shape) bool {
        return s == .statement or s == .c_block;
    }
};

pub const Category = enum {
    events,
    motion,
    control,
    operators,
};

pub const SlotDef = struct { ty: ValueType, default: Literal };

pub const KindInfo = struct {
    shape: Shape,
    category: Category,
    label: []const u8,
    inputs: []const SlotDef = &.{},
    bodies: u8 = 0,
    output: ?ValueType = null,
};

pub const BlockKind = enum {
    when_run,
    move,
    turn,
    repeat,
    if_then,
    if_else,
    add,
    greater_than,

    pub fn info(kind: BlockKind) *const KindInfo {
        return &table[@backingInt(kind)];
    }
};

fn num(d: f64) SlotDef {
    return .{ .ty = .number, .default = .{ .number = d } };
}

fn cond() SlotDef {
    return .{ .ty = .boolean, .default = .{ .boolean = false } };
}

fn define(kind: BlockKind) KindInfo {
    return switch (kind) {
        .when_run => .{
            .shape = .hat,
            .category = .events,
            .label = "when run",
        },
        .move => .{
            .shape = .statement,
            .category = .motion,
            .label = "move {} steps",
            .inputs = &.{num(10)},
        },
        .turn => .{
            .shape = .statement,
            .category = .motion,
            .label = "turn {} degrees",
            .inputs = &.{num(15)},
        },
        .repeat => .{
            .shape = .c_block,
            .category = .control,
            .label = "repeat {}",
            .inputs = &.{num(10)},
            .bodies = 1,
        },
        .if_then => .{
            .shape = .c_block,
            .category = .control,
            .label = "if {} then",
            .inputs = &.{cond()},
            .bodies = 1,
        },
        .if_else => .{
            .shape = .c_block,
            .category = .control,
            .label = "if {} then",
            .inputs = &.{cond()},
            .bodies = 2,
        },
        .add => .{
            .shape = .reporter,
            .category = .operators,
            .label = "{} + {}",
            .inputs = &.{ num(0), num(0) },
            .output = .number,
        },
        .greater_than => .{
            .shape = .reporter,
            .category = .operators,
            .label = "{} > {}",
            .inputs = &.{ num(0), num(0) },
            .output = .boolean,
        },
    };
}

fn check(comptime kind: BlockKind, comptime info: KindInfo) void {
    const name = @tagName(kind);
    if (std.mem.count(u8, info.label, "{}") != info.inputs.len)
        @compileError(name ++ ": number of {} in label must equal number of inputs");
    if ((info.shape == .c_block) != (info.bodies > 0))
        @compileError(name ++ ": c_blocks, and only c_blocks, have bodies");
    if ((info.shape == .reporter) != (info.output != null))
        @compileError(name ++ ": reporters, and only reporters, have an output type");
}

const table = blk: {
    var t: [std.enums.values(BlockKind).len]KindInfo = undefined;
    for (std.enums.values(BlockKind)) |kind| {
        const info = define(kind);
        check(kind, info);
        t[@backingInt(kind)] = info;
    }
    break :blk t;
};

const std = @import("std");
const Allocator = std.mem.Allocator;

const block = @import("../model/block.zig");
const Workspace = @import("../model/workspace.zig").Workspace;
const Metrics = @import("metrics.zig").Metrics;
const kinds = @import("../model/kinds.zig");
const Literal = @import("../model/value.zig").Literal;
const BlockId = block.BlockId;

pub const Rect = struct {
    x: f32 = 0,
    y: f32 = 0,
    w: f32 = 0,
    h: f32 = 0,

    pub fn contains(r: Rect, px: f32, py: f32) bool {
        return px >= r.x and px < r.x + r.w and py >= r.y and py < r.y + r.h;
    }
};

pub const Measure = struct {
    ctx: ?*anyopaque = null,
    widthFn: *const fn (ctx: ?*anyopaque, text: []const u8) f32,

    pub fn width(m: Measure, text: []const u8) f32 {
        return m.widthFn(m.ctx, text);
    }
};

pub const max_pieces = 2 * kinds.max_inputs + 1;

pub const Piece = union(enum) {
    text: struct { str: []const u8, x: f32 },
    slot: struct { index: u8, rect: Rect },
};

pub const BlockLayout = struct {
    rect: Rect = .{},
    valid: bool = false,
    pieces: [max_pieces]Piece = undefined,
    piece_count: u8 = 0,

    fn addPiece(bl: *BlockLayout, piece: Piece) void {
        bl.pieces[bl.piece_count] = piece;
        bl.piece_count += 1;
    }

    pub fn usedPieces(bl: *const BlockLayout) []const Piece {
        return bl.pieces[0..bl.piece_count];
    }
};

pub const Layout = struct {
    items: std.ArrayList(BlockLayout) = .empty,

    pub fn deinit(lay: *Layout, gpa: Allocator) void {
        lay.items.deinit(gpa);
    }

    pub fn get(lay: *const Layout, id: BlockId) BlockLayout {
        return lay.items.items[id.index()];
    }

    pub fn compute(lay: *Layout, gpa: Allocator, ws: *const Workspace, m: Metrics, measure: Measure) Allocator.Error!void {
        try lay.items.resize(gpa, ws.blocks.items.len);
        @memset(lay.items.items, .{});

        const pass: Pass = .{ .lay = lay, .ws = ws, .m = m, .measure = measure };

        for (ws.roots.items) |root| {
            const pos = ws.getConst(root).pos;
            _ = pass.stack(root, pos.x, pos.y);
        }
    }
};

const Pass = struct {
    lay: *Layout,
    ws: *const Workspace,
    m: Metrics,
    measure: Measure,

    fn stack(p: Pass, first: BlockId, x: f32, y0: f32) f32 {
        var y = y0;
        var cur = first;
        while (cur != .none) : (cur = p.ws.getConst(cur).next) {
            y += p.blockRect(cur, x, y);
        }
        return y - y0;
    }

    fn blockRect(p: Pass, id: BlockId, x: f32, y: f32) f32 {
        const b = p.ws.getConst(id);
        const info = b.kind.info();
        const h = p.m.min_height;
        var out: BlockLayout = .{ .valid = true };

        var cursor = x + p.m.pad_x;
        var slot_i: u8 = 0;
        var it = std.mem.splitSequence(u8, info.label, "{}");
        var first = true;
        while (it.next()) |raw| {
            if (!first) {
                const w = p.slotWidth(&b.inputs[slot_i].literal);
                out.addPiece(.{ .slot = .{
                    .index = slot_i,
                    .rect = .{ .x = cursor, .y = y + (h - p.m.slot_h) / 2, .w = w, .h = p.m.slot_h },
                } });
                cursor += w + p.m.gap;
                slot_i += 1;
            }
            first = false;

            const text = std.mem.trim(u8, raw, " ");
            if (text.len > 0) {
                out.addPiece(.{ .text = .{ .str = text, .x = cursor } });
                cursor += p.measure.width(text) + p.m.gap;
            } 
        }
        cursor += p.m.pad_x - p.m.gap;

        out.rect = .{ .x = x, .y = y, .w = cursor - x, .h = h };

        p.lay.items.items[id.index()] = out;
        return h;
    }

    fn slotWidth(p: Pass, lit: *const Literal) f32 {
        var buf: [64]u8 = undefined;
        const text = literalText(lit, &buf);
        return @max(p.m.slot_min_w, p.measure.width(text) + 2 * p.m.slot_pad_x);
    }
};

pub fn literalText(lit: *const Literal, buf: []u8) []const u8 {
    return switch (lit.*) {
        .number => |n| std.mem.print(buf, "{d}", .{n}) catch "?",
        .boolean => "",
        .text => |*t| t.slice(),
    };
}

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

pub const Size = struct {
    w: f32,
    h: f32,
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
    header_h: f32 = 0,
    bodies: [kinds.max_bodies]Rect = @splat(.{}),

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

    fn stack(p: Pass, first: BlockId, x: f32, y0: f32) Size {
        var y = y0;
        var w: f32 = 0;
        var cur = first;
        while (cur != .none) : (cur = p.ws.getConst(cur).next) {
            const s = p.layoutBlock(cur, x, y);
            y += s.h;
            w = @max(w, s.w);
        }
        return .{ .w = w, .h = y - y0 };
    }

    fn layoutBlock(p: Pass, id: BlockId, x: f32, y: f32) Size {
        const b = p.ws.getConst(id);
        const info = b.kind.info();
        var out: BlockLayout = .{ .valid = true };

        const is_bool = if (info.output) |o| o == .boolean else false;
        const pad = if (is_bool) p.m.hex_pad else p.m.pad_x;

        var cursor = x + pad;
        var tallest: f32 = 0;
        var slot_i: u8 = 0;
        var it = std.mem.splitSequence(u8, info.label, "{}");
        var first = true;
        while (it.next()) |raw| {
            if (!first) {
                const slot = &b.inputs[slot_i];
                const size: Size = if (slot.block != .none) p.layoutBlock(slot.block, cursor, y) else .{ .w = p.literalWidth(&slot.literal), .h = p.m.slot_h };

                out.addPiece(.{ .slot = .{
                    .index = slot_i,
                    .rect = .{ .x = cursor, .y = y, .w = size.w, .h = size.h },
                } });

                tallest = @max(tallest, size.h);

                cursor += size.w + p.m.gap;
                slot_i += 1;
            }
            first = false;

            const text = std.mem.trim(u8, raw, " ");
            if (text.len > 0) {
                out.addPiece(.{ .text = .{ .str = text, .x = cursor } });
                cursor += p.measure.width(text) + p.m.gap;
            }
        }
        cursor += pad - p.m.gap;

        const min_h = if (info.shape == .reporter) p.m.reporter_min_h else p.m.min_height;
        const h = @max(min_h, tallest + 2 * p.m.pad_y);

        for (out.pieces[0..out.piece_count]) |*piece| switch (piece.*) {
            .slot => |*s| {
                const dy = (h - s.rect.h) / 2;
                s.rect.y += dy;
                const child = b.inputs[s.index].block;
                if (child != .none) p.shift(child, dy);
            },
            .text => {},
        };

        var total_h = h;
        var width = cursor - x;
        if (info.bodies > 0) {
            var cy = y + h;
            for (0..info.bodies) |n| {
                if (n > 0) cy += p.m.else_h;
                const bx = x + p.m.arm_w;
                const head = b.bodies[n];
                const body: Size = if (head != .none) p.stack(head, bx, cy) else .{ .w = p.m.empty_body_w, .h = p.m.empty_body_h };
                out.bodies[n] = .{ .x = bx, .y = cy, .w = body.w, .h = body.h };
                width = @max(width, p.m.arm_w + body.w);
                cy += body.h;
            }
            cy += p.m.bottom_arm_h;
            total_h = cy - y;
        }

        out.header_h = h;
        out.rect = .{ .x = x, .y = y, .w = width, .h = total_h };

        p.lay.items.items[id.index()] = out;
        return .{ .w = width, .h = total_h };
    }

    fn shift(p: Pass, id: BlockId, dy: f32) void {
        const bl = &p.lay.items.items[id.index()];
        bl.rect.y += dy;
        for (bl.pieces[0..bl.piece_count]) |*piece| switch (piece.*) {
            .slot => |*s| s.rect.y += dy,
            .text => {},
        };
        const b = p.ws.getConst(id);

        std.debug.assert(b.kind.info().shape == .reporter);
        for (b.inputs[0..b.kind.info().inputs.len]) |slot| {
            if (slot.block != .none) p.shift(slot.block, dy);
        }
    }

    fn literalWidth(p: Pass, lit: *const Literal) f32 {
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

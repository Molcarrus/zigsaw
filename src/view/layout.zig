const std = @import("std");
const Allocator = std.mem.Allocator;

const block = @import("../model/block.zig");
const Workspace = @import("../model/workspace.zig").Workspace;
const Metrics = @import("metrics.zig").Metrics;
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

pub const BlockLayout = struct {
    rect: Rect = .{},
    valid: bool = false,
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
        const label = p.ws.getConst(id).kind.info().label;
        const w = p.measure.width(label) + 2 * p.m.pad_x;
        const h = p.m.min_height;

        p.lay.items.items[id.index()] = .{
            .rect = .{ .x = x, .y = y, .w = w, .h = h },
            .valid = true,
        };
        return h;
    }
};

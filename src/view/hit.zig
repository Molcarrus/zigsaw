const std = @import("std");

const block = @import("../model/block.zig");
const Workspace = @import("../model/workspace.zig").Workspace;
const Target = @import("../model/workspace.zig").Target;
const layout = @import("layout.zig");
const Metrics = @import("metrics.zig").Metrics;
const kinds = @import("../model/kinds.zig");
const BlockId = block.BlockId;
const Layout = layout.Layout;
const Rect = layout.Rect;
const Vec2 = block.Vec2;

pub fn hitTest(ws: *const Workspace, lay: *const Layout, m: Metrics, x: f32, y: f32) ?BlockId {
    const q: Query = .{ .ws = ws, .lay = lay, .m = m, .x = x, .y = y };
    var i = ws.roots.items.len;
    while (i > 0) {
        i -= 1;
        if (q.stack(ws.roots.items[i])) |id| return id;
    }
    return null;
}

const Query = struct {
    ws: *const Workspace,
    lay: *const Layout,
    m: Metrics,
    x: f32,
    y: f32,

    fn stack(q: Query, first: BlockId) ?BlockId {
        var cur = first;
        while (cur != .none) : (cur = q.ws.getConst(cur).next) {
            if (q.blockAt(cur)) |id| return id;
        }
        return null;
    }

    fn blockAt(q: Query, id: BlockId) ?BlockId {
        if (id.index() >= q.lay.items.items.len) return null;
        const bl = q.lay.get(id);
        if (!bl.valid) return null;
        const b = q.ws.getConst(id);
        const info = b.kind.info();

        for (b.inputs[0..info.inputs.len]) |slot| {
            if (slot.block != .none) {
                if (q.blockAt(slot.block)) |hit| return hit;
            }
        }

        for (b.bodies[0..info.bodies]) |head| {
            if (head != .none) {
                if (q.stack(head)) |hit| return hit;
            }
        }

        return if (ownArea(q.m, bl, info, q.x, q.y)) id else null;
    }
};

pub const Connection = struct {
    target: Target,
    area: Rect,
};

pub const max_connections = 1 + kinds.max_bodies + kinds.max_inputs;

pub fn coonectionArea(lay: *const Layout, target: Target) Rect {
    const bl = lay.get(target.parent);
    return switch (target.link) {
        .root => unreachable,
        .next => .{ .x = bl.rect.x, .y = bl.rect.y + bl.rect.h },
        .body => |n| .{ .x = bl.bodies[n].x, .y = bl.bodies[n].y },
        .input => |n| for (bl.usedPieces()) |piece| {
            switch (piece) {
                .slot => |s| if (s.index == n) break s.rect,
                .text => {},
            }
        } else unreachable,
    };
}

pub fn connectionsOf(ws: *const Workspace, lay: *const Layout, id: BlockId, buf: *[max_connections]Connection) []Connection {
    const info = ws.getConst(id).kind.info();
    var n: usize = 0;
    if (info.shape != .reporter) {
        buf[n] = .{ .target = .{ .parent = id, .link = .next }, .area = undefined };
        n += 1;
    }
    for (0..info.bodies) |k| {
        buf[n] = .{ .target = .{ .parent = id, .link = .{ .body = @intCast(k) } }, .area = undefined };
        n += 1;
    }
    for (0..info.inputs.len) |k| {
        buf[n] = .{ .target = .{ .parent = id, .link = .{ .input = @intCast(k) } }, .area = undefined };
        n += 1;
    }
    for (buf[0..n]) |*c| c.area = coonectionArea(lay, c.target);
    return buf[0..n];
}

pub fn dragConnector(ws: *const Workspace, lay: *const Layout, id: BlockId) ?Vec2 {
    const b = ws.getConst(id);
    return switch (b.kind.info().shape) {
        .hat => null,
        .statement, .c_block => b.pos,
        .reporter => .{ .x = b.pos.x, .y = b.pos.y + lay.get(id).rect.h / 2 },
    };
}

fn ownArea(m: Metrics, bl: layout.BlockLayout, info: *const kinds.KindInfo, x: f32, y: f32) bool {
    const r = bl.rect;
    switch (info.shape) {
        .hat => {
            var with_cap = r;
            with_cap.y -= m.hat_cap_h;
            with_cap.h += m.hat_cap_h;
            return with_cap.contains(x, y);
        },
        .c_block => {
            if (!r.contains(x, y)) return false;

            for (bl.bodies[0..info.bodies]) |body| {
                const inside: Rect = .{ .x = body.x, .y = body.y, .w = r.x + r.w - body.x, .h = body.h };
                if (inside.contains(x, y)) return false;
            }

            return true;
        },
        .statement, .reporter => return r.contains(x, y),
    }
}

fn distToRect(p: Vec2, r: Rect) f32 {
    const dx = @max(r.x - p.x, 0, p.x - (r.x + r.w));
    const dy = @max(r.y - p.y, 0, p.y - (r.y + r.h));
    return @sqrt(dx * dx + dy * dy);
}

pub fn findSnap(ws: *const Workspace, lay: *const Layout, dragged: BlockId, radius: f32) ?Target {
    const from = dragConnector(ws, lay, dragged) orelse return null;
    var best: ?Target = null;
    var best_d = radius;
    var best_area: f32 = std.math.floatMax(f32);

    for (lay.items.items, 0..) |bl, i| {
        if (!bl.valid or !ws.blocks.items[i].alive) continue;
        const id = BlockId.fromIndex(@intCast(i));

        if (ws.isInside(id, dragged)) continue;

        var buf: [max_connections]Connection = undefined;
        for (connectionsOf(ws, lay, id, &buf)) |c| {
            const d = distToRect(from, c.area);
            if (d > best_d) continue;

            const area = c.area.w * c.area.h;
            if (d == best_d and area >= best_area) continue;
            if (!ws.canAttach(dragged, c.target)) continue;
            best = c.target;
            best_d = d;
            best_area = area;
        }
    }
    return best;
}

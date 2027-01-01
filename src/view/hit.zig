const std = @import("std");

const block = @import("../model/block.zig");
const Workspace = @import("../model/workspace.zig").Workspace;
const layout = @import("layout.zig");
const Metrics = @import("metrics.zig").Metrics;
const kinds = @import("../model/kinds.zig");
const BlockId = block.BlockId;
const Layout = layout.Layout;
const Rect = layout.Rect;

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

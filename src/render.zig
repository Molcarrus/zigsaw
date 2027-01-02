const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Workspace = zigsaw.workspace.Workspace;
const layout = zigsaw.layout;
const Metrics = zigsaw.metrics.Metrics;
const BlockId = zigsaw.block.BlockId;
const Category = zigsaw.kinds.Category;

const shapes = @import("shapes.zig");

pub const Renderer = struct {
    font: rl.Font,
    m: Metrics,

    pub fn measure(r: *Renderer) layout.Measure {
        return .{ .ctx = r, .widthFn = measureFn };
    }

    fn measureFn(ctx: ?*anyopaque, text: []const u8) f32 {
        const r: *Renderer = @ptrCast(@alignCast(ctx.?));
        var buf: [256]u8 = undefined;

        return rl.measureTextEx(r.font, toZ(&buf, text), r.m.font_size, r.m.text_spacing).x;
    }

    pub fn drawStack(r: *Renderer, ws: *const Workspace, lay: *const layout.Layout, first: BlockId) void {
        var cur = first;
        while (cur != .none) : (cur = ws.getConst(cur).next) {
            r.drawBlock(ws, lay, cur);
        }
    }

    pub fn drawWorkspace(r: *Renderer, ws: *const Workspace, lay: *const layout.Layout) void {
        for (ws.roots.items) |root| {
            r.drawStack(ws, lay, root);
        }
    }

    fn drawBlock(r: *Renderer, ws: *const Workspace, lay: *const layout.Layout, id: BlockId) void {
        const bl = lay.get(id);
        if (!bl.valid) return;
        const b = ws.getConst(id);
        const info = b.kind.info();
        const fill = categoryColor(info.category);

        const line = darker(fill);
        switch (info.shape) {
            .hat => shapes.hat(r.m, bl.rect, fill, line),
            .statement => shapes.statement(r.m, bl.rect, fill, line),
            .c_block => {
                shapes.cBlock(r.m, bl, info.bodies, fill, line);
                for (1..info.bodies) |n| {
                    const ey = bl.bodies[n].y - r.m.else_h;
                    r.drawText("else", bl.rect.x + r.m.pad_x, ey + r.m.else_h / 2, .white);
                }
            },
            .reporter => {
                const is_bool = if (info.output) |o| o == .boolean else false;
                if (is_bool) shapes.hexagon(r.m, bl.rect, fill, line) else shapes.pill(r.m, bl.rect, fill, line);
            },
        }

        const centre_y = bl.rect.y + bl.header_h / 2;
        for (bl.usedPieces()) |piece| switch (piece) {
            .text => |t| r.drawText(t.str, t.x, centre_y, .white),
            .slot => |s| {
                const slot = &b.inputs[s.index];
                if (slot.block != .none) {
                    r.drawBlock(ws, lay, slot.block);
                } else {
                    r.drawSlot(&slot.literal, s.rect, fill);
                }
            },
        };

        for (b.bodies[0..info.bodies]) |head| {
            if (head != .none) r.drawStack(ws, lay, head);
        }
    }

    fn drawSlot(r: *Renderer, lit: *const zigsaw.value.Literal, rect: layout.Rect, fill: rl.Color) void {
        const rr = toRl(rect);
        switch (lit.*) {
            .boolean => shapes.hexagon(r.m, rect, darker(fill), darker(fill)),
            else => {
                rl.drawRectangleRounded(rr, 1.0, 8.0, .white);
                var buf: [64]u8 = undefined;
                const text = layout.literalText(lit, &buf);
                const tx = rect.x + (rect.w - r.textWidth(text)) / 2;

                r.drawText(text, tx, rect.y + rect.h / 2, .{ .r = 60, .g = 60, .b = 60, .a = 255 });
            },
        }
    }

    pub fn drawHover(r: *Renderer, lay: *const layout.Layout, id: BlockId, zoom: f32) void {
        _ = r;
        if (id.index() >= lay.items.items.len) return;
        const bl = lay.get(id);
        if (!bl.valid) return;

        rl.drawRectangleLinesEx(toRl(bl.rect), 2 / zoom, .{ .r = 255, .g = 230, .b = 0, .a = 255 });
    }

    pub fn drawDebug(r: *Renderer, ws: *const Workspace, lay: *const layout.Layout, zoom: f32) void {
        _ = r;
        for (lay.items.items, 0..) |bl, i| {
            if (!bl.valid) continue;

            rl.drawRectangleLinesEx(toRl(bl.rect), 1, .red);
            for (bl.usedPieces()) |piece| switch (piece) {
                .slot => |s| rl.drawRectangleLinesEx(toRl(s.rect), 1, .blue),
                .text => {},
            };

            for (bl.bodies) |body| {
                if (body.h > 0) rl.drawRectangleLinesEx(toRl(body), 1, .green);
            }

            var buf: [16]u8 = undefined;

            const s = std.mem.printSentinel(&buf, "#{d}", .{i}, 0) catch continue;

            rl.drawText(s, @intFromFloat(bl.rect.x + bl.rect.w + 4), @intFromFloat(bl.rect.y), 10, .red);
        }

        const radius = 4 / zoom;
        for (lay.items.items, 0..) |bl, i| {
            if (!bl.valid or !ws.blocks.items[i].alive) continue;
            var buf: [zigsaw.hit.max_connections]zigsaw.hit.Connection = undefined;
            for (zigsaw.hit.connectionsOf(ws, lay, .fromIndex(@intCast(i)), &buf)) |c| {
                const color: rl.Color = switch (c.target.link) {
                    .next => .blue,
                    .body => .purple,
                    else => continue,
                };
                rl.drawCircleV(.{ .x = c.area.x, .y = c.area.y }, radius, color);
            }
        }
    }

    pub fn drawSnap(r: *Renderer, lay: *const layout.Layout, target: zigsaw.workspace.Target, zoom: f32) void {
        const a = zigsaw.hit.coonectionArea(lay, target);
        const yellow: rl.Color = .{ .r = 255, .g = 220, .b = 0, .a = 255 };

        switch (target.link) {
            .input => rl.drawRectangleLinesEx(toRl(a), 3 / zoom, yellow),
            else => {
                const len = r.m.notch_x + r.m.notch_w + 40;
                rl.drawLineEx(.{ .x = a.x, .y = a.y }, .{ .x = a.x + len, .y = a.y }, 4 / zoom, yellow);
                rl.drawCircleV(.{ .x = a.x, .y = a.y }, 5 / zoom, yellow);
            },
        }
    }

    fn textWidth(r: *Renderer, s: []const u8) f32 {
        var buf: [256]u8 = undefined;

        return rl.measureTextEx(r.font, toZ(&buf, s), r.m.font_size, r.m.text_spacing).x;
    }

    fn drawText(r: *Renderer, s: []const u8, x: f32, centre_y: f32, color: rl.Color) void {
        var buf: [256]u8 = undefined;
        const pos: rl.Vector2 = .{ .x = x, .y = centre_y - r.m.font_size / 2 };
        rl.drawTextEx(r.font, toZ(&buf, s), pos, r.m.font_size, r.m.text_spacing, color);
    }
};

pub fn drawGrid(camera: rl.Camera2D) void {
    const step: f32 = 40;
    const color: rl.Color = .{ .r = 228, .g = 228, .b = 228, .a = 255 };
    const screen_w: f32 = @floatFromInt(rl.getScreenWidth());
    const screen_h: f32 = @floatFromInt(rl.getScreenHeight());
    const tl = rl.getScreenToWorld2D(.{ .x = 0, .y = 0 }, camera);
    const br = rl.getScreenToWorld2D(.{ .x = screen_w, .y = screen_h }, camera);

    var x = @floor(tl.x / step) * step;
    while (x < br.x) : (x += step) {
        rl.drawLineV(.{ .x = x, .y = tl.y }, .{ .x = x, .y = br.y }, color);
    }
    var y = @floor(tl.y / step) * step;
    while (y < br.y) : (y += step) {
        rl.drawLineV(.{ .x = tl.x, .y = y }, .{ .x = br.x, .y = y }, color);
    }
}

pub fn drawTrash(width: f32, over: bool) void {
    const h: f32 = @floatFromInt(rl.getScreenHeight());
    const fill: rl.Color = if (over) .{ .r = 230, .g = 60, .b = 60, .a = 110 } else .{ .r = 120, .g = 120, .b = 120, .a = 45 };
    rl.drawRectangleRec(.{ .x = 0, .y = 0, .width = width, .height = h }, fill);
    rl.drawLineEx(.{ .x = width, .y = 0 }, .{ .x = width, .y = h }, 2, if (over) .red else .gray);
    rl.drawText("delete", 12, @intFromFloat(h / 2), 14, if (over) .red else .dark_gray);
}

fn toZ(buf: []u8, s: []const u8) [:0]const u8 {
    const n = @min(s.len, buf.len - 1);
    @memcpy(buf[0..n], s[0..n]);
    buf[n] = 0;
    return buf[0..n :0];
}

fn toRl(r: layout.Rect) rl.Rectangle {
    return .{ .x = r.x, .y = r.y, .width = r.w, .height = r.h };
}

fn categoryColor(c: Category) rl.Color {
    return switch (c) {
        .events => .{ .r = 255, .g = 191, .b = 0, .a = 255 },
        .motion => .{ .r = 76, .g = 151, .b = 255, .a = 255 },
        .control => .{ .r = 255, .g = 171, .b = 25, .a = 255 },
        .operators => .{ .r = 89, .g = 192, .b = 89, .a = 255 },
    };
}

fn darker(c: rl.Color) rl.Color {
    return .{ .r = c.r / 4 * 3, .g = c.g / 4 * 3, .b = c.b / 4 * 3, .a = c.a };
}

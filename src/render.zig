const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Workspace = zigsaw.workspace.Workspace;
const layout = zigsaw.layout;
const Metrics = zigsaw.metrics.Metrics;
const BlockId = zigsaw.block.BlockId;
const Category = zigsaw.kinds.Category;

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

        switch (info.shape) {
            .reporter => rl.drawRectangleRounded(toRl(bl.rect), 0.5, 8, fill),
            .c_block => r.drawCShape(bl, info.bodies, fill),
            else => {
                rl.drawRectangleRec(toRl(bl.rect), fill);
                rl.drawRectangleLinesEx(toRl(bl.rect), 1, darker(fill));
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

    fn drawCShape(r: *Renderer, bl: layout.BlockLayout, body_count: u8, fill: rl.Color) void {
        const x = bl.rect.x;
        const y = bl.rect.y;
        const w = bl.rect.w;
        const arm = r.m.arm_w;

        rl.drawRectangleRec(.{ .x = x, .y = y, .width = w, .height = bl.header_h }, fill);
        rl.drawRectangleRec(.{ .x = x, .y = y, .width = arm, .height = bl.rect.h }, fill);
        rl.drawRectangleRec(.{ .x = x, .y = y + bl.rect.h - r.m.bottom_arm_h, .width = w, .height = r.m.bottom_arm_h }, fill);

        for (1..body_count) |n| {
            const ey = bl.bodies[n].y - r.m.else_h;
            rl.drawRectangleRec(.{ .x = x, .y = ey, .width = w, .height = r.m.else_h }, fill);
            r.drawText("else", x + r.m.pad_x, ey + r.m.else_h / 2, .white);
        }
    }

    fn drawSlot(r: *Renderer, lit: *const zigsaw.value.Literal, rect: layout.Rect, fill: rl.Color) void {
        const rr = toRl(rect);
        switch (lit.*) {
            .boolean => rl.drawRectangleRounded(rr, 1.0, 8, darker(fill)),
            else => {
                rl.drawRectangleRounded(rr, 1.0, 8.0, .white);
                var buf: [64]u8 = undefined;
                const text = layout.literalText(lit, &buf);
                const tx = rect.x + (rect.w - r.textWidth(text)) / 2;

                r.drawText(text, tx, rect.y + rect.h / 2, .{ .r = 60, .g = 60, .b = 60, .a = 255 });
            },
        }
    }

    pub fn drawDebug(r: *Renderer, lay: *const layout.Layout) void {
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

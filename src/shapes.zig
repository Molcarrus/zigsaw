const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Metrics = zigsaw.metrics.Metrics;
const layout = zigsaw.layout;
const Rect = layout.Rect;

fn v(x: f32, y: f32) rl.Vector2 {
    return .{ .x = x, .y = y };
}

fn rect(x: f32, y: f32, w: f32, h: f32, color: rl.Color) void {
    if (w <= 0 or h <= 0) return;
    rl.drawRectangleRec(.{ .x = x, .y = y, .width = w, .height = h }, color);
}

fn tri(a: rl.Vector2, b: rl.Vector2, c: rl.Vector2, color: rl.Color) void {
    const cross = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
    if (cross < 0) rl.drawTriangle(a, b, c, color) else rl.drawTriangle(a, c, b, color);
}

const Path = struct {
    pts: [96]rl.Vector2 = undefined,
    len: usize = 0,

    fn add(p: *Path, x: f32, y: f32) void {
        p.pts[p.len] = v(x, y);
        p.len += 1;
    }

    fn dip(p: *Path, m: Metrics, block_x: f32, y: f32, rightwards: bool) void {
        const a = block_x + m.notch_x;
        const b = a + m.notch_w;
        const s = m.notch_slope;
        const d = m.notch_h;
        if (rightwards) {
            p.add(a, y);
            p.add(a + s, y + d);
            p.add(b - s, y + d);
            p.add(b, y);
        } else {
            p.add(b, y);
            p.add(b - s, y + d);
            p.add(a + s, y + d);
            p.add(a, y);
        }
    }

    fn stroke(p: *const Path, thick: f32, color: rl.Color) void {
        for (0..p.len) |i| {
            rl.drawLineEx(p.pts[i], p.pts[(i + 1) % p.len], thick, color);
        }
    }
};

fn fillTopStrip(m: Metrics, x: f32, y: f32, w: f32, color: rl.Color) void {
    const a = x + m.notch_x;
    const b = a + m.notch_w;
    const s = m.notch_slope;
    const d = m.notch_h;
    rect(x, y, a - x, d, color);
    rect(b, y, x + w - b, d, color);
    tri(v(a, y), v(a, y + d), v(a + s, y + d), color);
    tri(v(b, y), v(b, y + d), v(b - s, y + d), color);
}

fn fillTab(m: Metrics, x: f32, y: f32, color: rl.Color) void {
    const a = x + m.notch_x;
    const b = a + m.notch_w;
    const s = m.notch_slope;
    const d = m.notch_h;
    rect(a + s, y, m.notch_w - 2 * s, d, color);
    tri(v(a, y), v(a + s, y), v(a + s, y + d), color);
    tri(v(b - s, y), v(b, y), v(b - s, y + d), color);
}

pub fn statement(m: Metrics, r: Rect, fill: rl.Color, line: rl.Color) void {
    fillTopStrip(m, r.x, r.y, r.w, fill);
    rect(r.x, r.y + m.notch_h, r.w, r.h - m.notch_h, fill);
    fillTab(m, r.x, r.y + r.h, fill);

    var p: Path = .{};
    p.add(r.x, r.y);
    p.dip(m, r.x, r.y, true);
    p.add(r.x + r.w, r.y);
    p.add(r.x + r.w, r.y + r.h);
    p.dip(m, r.x, r.y + r.h, false);
    p.add(r.x, r.y + r.h);
    p.stroke(m.outline_w, line);
}

pub fn hat(m: Metrics, r: Rect, fill: rl.Color, line: rl.Color) void {
    const cap_w = @min(m.hat_cap_w, r.w);
    const rx = cap_w / 2;
    const cx = r.x + rx;
    rl.drawEllipse(@intFromFloat(cx), @intFromFloat(r.y), rx, m.hat_cap_h, fill);
    rect(r.x, r.y, r.w, r.h, fill);
    fillTab(m, r.x, r.y + r.h, fill);

    var p: Path = .{};
    const steps = 12;
    for (0..steps + 1) |i| {
        const t = std.math.pi * (1 - @as(f32, @floatFromInt(i)) / steps);
        p.add(cx + rx * @cos(t), r.y - m.hat_cap_h * @sin(t));
    }
    p.add(r.x + r.w, r.y);
    p.add(r.x + r.w, r.y + r.h);
    p.dip(m, r.x, r.y + r.h, false);
    p.add(r.x, r.y + r.h);
    p.stroke(m.outline_w, line);
}

pub fn cBlock(m: Metrics, bl: layout.BlockLayout, body_count: u8, fill: rl.Color, line: rl.Color) void {
    const r = bl.rect;
    const hh = bl.header_h;
    const bx = r.x + m.arm_w;
    const bottom_y = r.y + r.h - m.bottom_arm_h;

    fillTopStrip(m, r.x, r.y, r.w, fill);
    rect(r.x, r.y + m.notch_h, r.w, hh - m.notch_h, fill);
    fillTab(m, bx, r.y + hh, fill);
    rect(r.x, r.y + hh, m.arm_w, r.h - hh, fill);
    for (1..body_count) |n| {
        const ey = bl.bodies[n].y - m.else_h;
        rect(r.x, ey, r.w, m.else_h, fill);
        fillTab(m, bx, ey + m.else_h, fill);
    }
    rect(r.x, bottom_y, r.w, m.bottom_arm_h, fill);
    fillTab(m, r.x, r.y + r.h, fill);

    var p: Path = .{};
    p.add(r.x, r.y);
    p.dip(m, r.x, r.y, true);
    p.add(r.x + r.w, r.y);
    p.add(r.x + r.w, r.y + hh);
    p.dip(m, bx, r.y + hh, false);
    p.add(bx, r.y + hh);
    for (0..body_count) |n| {
        const body = bl.bodies[n];
        const body_bottom = body.y + body.h;
        p.add(bx, body_bottom);
        if (n + 1 < body_count) {
            const bar_bottom = body_bottom + m.else_h;
            p.add(r.x + r.w, body_bottom);
            p.add(r.x + r.w, bar_bottom);
            p.dip(m, bx, bar_bottom, false);
            p.add(bx, bar_bottom);
        }
    }
    p.add(r.x + r.w, bottom_y);
    p.add(r.x + r.w, r.y + r.h);
    p.dip(m, r.x, r.y + r.h, false);
    p.add(r.x, r.y + r.h);
    p.stroke(m.outline_w, line);
}

pub fn pill(m: Metrics, r: Rect, fill: rl.Color, line: rl.Color) void {
    const rr: rl.Rectangle = .{ .x = r.x, .y = r.y, .width = r.w, .height = r.h };
    rl.drawRectangleRounded(rr, 1.0, 12, fill);
    rl.drawRectangleRoundedLinesEx(rr, 1.0, 12, m.outline_w, line);
}

pub fn hexagon(m: Metrics, r: Rect, fill: rl.Color, line: rl.Color) void {
    const k = r.h / 2;
    const left = r.x;
    const right = r.x + r.w;
    const mid = r.y + k;
    const bottom = r.y + r.h;

    rect(left + k, r.y, r.w - 2 * k, r.h, fill);
    tri(v(left, mid), v(left + k, r.y), v(left + k, bottom), fill);
    tri(v(right, mid), v(right - k, bottom), v(right - k, r.y), fill);

    var p: Path = .{};
    p.add(left, mid);
    p.add(left + k, r.y);
    p.add(right - k, r.y);
    p.add(right, mid);
    p.add(right - k, bottom);
    p.add(left + k, bottom);
    p.stroke(m.outline_w, line);
}

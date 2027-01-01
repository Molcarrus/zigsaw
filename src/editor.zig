const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Workspace = zigsaw.workspace.Workspace;
const Layout = zigsaw.layout.Layout;
const Metrics = zigsaw.metrics.Metrics;
const BlockId = zigsaw.block.BlockId;

pub const min_zoom: f32 = 0.3;
pub const max_zoom: f32 = 3.0;

pub const Editor = struct {
    camera: rl.Camera2D = .{
        .offset = .{ .x = 0, .y = 0 },
        .target = .{ .x = 0, .y = 0 },
        .rotation = 0,
        .zoom = 1,
    },
    mouse_world: rl.Vector2 = .{ .x = 0, .y = 0 },
    panning: bool = false,
    hovered: ?BlockId = null,

    pub fn update(e: *Editor, ws: *const Workspace, lay: *const Layout, m: Metrics) void {
        const mouse = rl.getMousePosition();

        const space = rl.isKeyDown(.space);
        e.panning = rl.isMouseButtonDown(.right) or rl.isMouseButtonDown(.middle) or (space and rl.isMouseButtonDown(.left));
        if (e.panning) {
            const d = rl.getMouseDelta();
            e.camera.target.x -= d.x / e.camera.zoom;
            e.camera.target.y -= d.y / e.camera.zoom;
        }

        const wheel = rl.getMouseWheelMove();
        if (wheel != 0) {
            const before = rl.getScreenToWorld2D(mouse, e.camera);
            e.camera.offset = mouse;
            e.camera.target = before;

            const z = e.camera.zoom * std.math.pow(f32, 1.1, wheel);
            e.camera.zoom = std.math.clamp(z, min_zoom, max_zoom);
        }

        if (rl.isKeyPressed(.home)) e.resetView();

        e.mouse_world = rl.getScreenToWorld2D(mouse, e.camera);

        e.hovered = if (e.panning)
            null
        else
            zigsaw.hit.hitTest(ws, lay, m, e.mouse_world.x, e.mouse_world.y);

        rl.setMouseCursor(if (e.hovered != .none) .pointing_hand else .default);
    }

    pub fn renderCamera(e: *const Editor) rl.Camera2D {
        const dpi = rl.getWindowScaleDPI();
        var c = e.camera;
        c.zoom *= dpi.x;
        c.offset.x *= dpi.x;
        c.offset.y *= dpi.y;
        return c;
    }

    pub fn resetView(e: *Editor) void {
        e.camera.offset = .{ .x = 0, .y = 0 };
        e.camera.target = .{ .x = 0, .y = 0 };
        e.camera.zoom = 1;
    }
};

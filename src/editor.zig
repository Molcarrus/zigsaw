const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Workspace = zigsaw.workspace.Workspace;
const Target = zigsaw.workspace.Target;
const Layout = zigsaw.layout.Layout;
const Metrics = zigsaw.metrics.Metrics;
const BlockId = zigsaw.block.BlockId;
const Vec2 = zigsaw.block.Vec2;

pub const min_zoom: f32 = 0.3;
pub const max_zoom: f32 = 3.0;
const drag_threshold: f32 = 4;
const snap_radius: f32 = 25;
pub const trash_w: f32 = 80;

const Origin = union(enum) {
    root: Vec2,
    attached: Target,
};

const Drag = union(enum) {
    idle,
    pressed: struct { id: BlockId, start: rl.Vector2, grab: Vec2 },
    dragging: struct { id: BlockId, grab: Vec2, origin: Origin },
};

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
    drag: Drag = .idle,
    snap: ?Target = null,
    over_trash: bool = false,

    pub fn update(e: *Editor, ws: *Workspace, lay: *const Layout, m: Metrics) void {
        const mouse = rl.getMousePosition();
        e.updateCamera(mouse);
        e.mouse_world = rl.getScreenToWorld2D(mouse, e.camera);
        e.updateDrag(ws, lay, m, mouse);

        rl.setMouseCursor(switch (e.drag) {
            .dragging => if (e.over_trash) .not_allowed else .resize_all,
            else => if (e.hovered != null) .pointing_hand else .default,
        });
    }

    pub fn dragged(e: *const Editor) ?BlockId {
        return switch (e.drag) {
            .dragging => |d| d.id,
            else => null,
        };
    }

    fn updateCamera(e: *Editor, mouse: rl.Vector2) void {
        const space = rl.isKeyDown(.space);
        const dragging = e.drag == .dragging;
        e.panning = rl.isMouseButtonDown(.right) or rl.isMouseButtonDown(.middle) or (space and !dragging and rl.isMouseButtonDown(.left));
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

    fn updateDrag(e: *Editor, ws: *Workspace, lay: *const Layout, m: Metrics, mouse: rl.Vector2) void {
        const mw = e.mouse_world;
        switch (e.drag) {
            .idle => {
                e.hovered = if (e.panning) null else zigsaw.hit.hitTest(ws, lay, m, mw.x, mw.y);

                if (e.hovered) |id| {
                    if (rl.isKeyPressed(.delete) or rl.isKeyPressed(.backspace)) {
                        if (rl.isKeyDown(.left_shift)) ws.destroyStack(id) else ws.destroy(id);
                        e.hovered = null;
                        checkModel(ws);
                        return;
                    }
                }

                if (e.panning or rl.isKeyDown(.space)) return;
                if (!rl.isMouseButtonPressed(.left)) return;
                const id = e.hovered orelse return;
                const r = lay.get(id).rect;
                e.drag = .{ .pressed = .{
                    .id = id,
                    .start = mouse,
                    .grab = .{ .x = mw.x - r.x, .y = mw.y - r.y },
                } };
            },
            .pressed => |p| {
                if (!rl.isMouseButtonDown(.left)) {
                    e.drag = .idle;
                    return;
                }
                const dx = mouse.x - p.start.x;
                const dy = mouse.y - p.start.y;
                if (dx * dx + dy * dy >= drag_threshold * drag_threshold) {
                    e.startDrag(ws, lay, p.id, p.grab);
                }
            },
            .dragging => |d| {
                e.hovered = null;
                ws.get(d.id).pos = .{ .x = mw.x - d.grab.x, .y = mw.y - d.grab.y };

                e.over_trash = mouse.x < trash_w;
                e.snap = if (e.over_trash) null else zigsaw.hit.findSnap(ws, lay, d.id, snap_radius / e.camera.zoom);

                if (rl.isKeyPressed(.escape)) {
                    e.snap = null;
                    e.over_trash = false;
                    e.cancelDrag(ws, d.id, d.origin);
                } else if (!rl.isMouseButtonDown(.left)) {
                    if (e.over_trash) {
                        ws.destroyStack(d.id);
                    } else if (e.snap) |target| {
                        ws.attach(d.id, target);
                    }
                    e.snap = null;
                    e.over_trash = false;
                    e.drag = .idle;
                    checkModel(ws);
                }
            },
        }
    }

    fn startDrag(e: *Editor, ws: *Workspace, lay: *const Layout, id: BlockId, grab: Vec2) void {
        const b = ws.getConst(id);
        const origin: Origin = if (b.link == .root) .{ .root = b.pos } else .{ .attached = .{ .parent = b.parent, .link = b.link } };

        const r = lay.get(id).rect;
        ws.detach(id, .{ .x = r.x, .y = r.y });
        ws.bringToFront(id);

        e.drag = .{ .dragging = .{ .id = id, .grab = grab, .origin = origin } };
        checkModel(ws);
    }

    fn cancelDrag(e: *Editor, ws: *Workspace, id: BlockId, origin: Origin) void {
        switch (origin) {
            .root => |pos| ws.get(id).pos = pos,
            .attached => |target| ws.attach(id, target),
        }
        e.drag = .idle;
        checkModel(ws);
    }
};

fn checkModel(ws: *const Workspace) void {
    if (!std.debug.runtime_safety) return;
    zigsaw.validate.validate(ws) catch |err|
        std.debug.panic("workspace invalid after a drag: {s}", .{@errorName(err)});
}

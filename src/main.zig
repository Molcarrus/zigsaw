const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Workspace = zigsaw.workspace.Workspace;
const Layout = zigsaw.layout.Layout;
const Renderer = @import("render.zig").Renderer;

fn buildDemo(ws: *Workspace) !void {
    const hat = try ws.create(.when_run, .{ .x = 100, .y = 100 });
    const a = try ws.create(.move, .{});
    const b = try ws.create(.turn, .{});
    const c = try ws.create(.move, .{});
    ws.attach(a, .{ .parent = hat, .link = .next });
    ws.attach(b, .{ .parent = a, .link = .next });
    ws.attach(c, .{ .parent = b, .link = .next });

    _ = try ws.create(.repeat, .{ .x = 450, .y = 100 }); 
    _ = try ws.create(.add, .{ .x = 450, .y = 250 });

    try zigsaw.validate.validate(ws);
}

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    
    const gpa = gpa_state.allocator();

    var ws = Workspace.init(gpa);
    defer ws.deinit();
    try buildDemo(&ws);

    rl.setConfigFlags(.{ .window_highdpi = true, .window_resizable = true });
    rl.initWindow(1280, 720, "Zigsaw");
    defer rl.closeWindow();
    rl.setTargetFPS(60);

    var renderer: Renderer = .{ .font = try rl.getFontDefault(), .m = .{} };

    var lay: Layout = .{};
    defer lay.deinit(gpa);
    var debug = false;

    while (!rl.windowShouldClose()) {
        if (rl.isKeyPressed(.f1)) debug = !debug;

        try lay.compute(gpa, &ws, renderer.m, renderer.measure());

        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.{ .r = 245, .g = 245, .b = 245, .a = 255 });

        renderer.drawWorkspace(&ws, &lay);
        if (debug) renderer.drawDebug(&lay);

        rl.drawFPS(10, 10);
        rl.drawText("F1: debug overlay", 10, 30, 10, .dark_gray);
    }
}
const std = @import("std");
const rl = @import("raylib");

const zigsaw = @import("zigsaw");
const Workspace = zigsaw.workspace.Workspace;
const Layout = zigsaw.layout.Layout;
const editor_mod = @import("editor.zig");
const Editor = editor_mod.Editor;
const render = @import("render.zig");
const Renderer = render.Renderer;

fn buildDemo(ws: *Workspace) !void {
    const hat = try ws.create(.when_run, .{ .x = 100, .y = 100 });
    const a = try ws.create(.move, .{});
    const b = try ws.create(.turn, .{});
    const c = try ws.create(.move, .{});
    ws.attach(a, .{ .parent = hat, .link = .next });
    ws.attach(b, .{ .parent = a, .link = .next });
    ws.attach(c, .{ .parent = b, .link = .next });

    // add plugged into the second move
    const sum = try ws.create(.add, .{});
    ws.attach(sum, .{ .parent = b, .link = .{ .input = 0 } }); // b = the turn block

    // nested: move (1 + (2 + 3)) as a separate script
    const mv2 = try ws.create(.move, .{ .x = 100, .y = 400 });
    const outer = try ws.create(.add, .{});
    const inner = try ws.create(.add, .{});
    ws.attach(outer, .{ .parent = mv2, .link = .{ .input = 0 } });
    ws.attach(inner, .{ .parent = outer, .link = .{ .input = 1 } });

    // boolean: if (0 > 0) then — header only, bodies come in step 4
    const cond = try ws.create(.if_then, .{ .x = 450, .y = 400 });
    const gt = try ws.create(.greater_than, .{});
    ws.attach(gt, .{ .parent = cond, .link = .{ .input = 0 } });

    // repeat 10 { move; repeat 10 { turn } }
    const rep = try ws.create(.repeat, .{ .x = 450, .y = 100 });
    const rm = try ws.create(.move, .{});
    const inner_rep = try ws.create(.repeat, .{});
    const rt = try ws.create(.turn, .{});
    ws.attach(rm, .{ .parent = rep, .link = .{ .body = 0 } });
    ws.attach(inner_rep, .{ .parent = rm, .link = .next });
    ws.attach(rt, .{ .parent = inner_rep, .link = .{ .body = 0 } });
    const after = try ws.create(.move, .{});
    ws.attach(after, .{ .parent = rep, .link = .next }); // below the whole repeat

    // if (0 > 0) then { move } else { turn }
    const ie = try ws.create(.if_else, .{ .x = 800, .y = 100 });
    const gt2 = try ws.create(.greater_than, .{});
    ws.attach(gt2, .{ .parent = ie, .link = .{ .input = 0 } });
    const im = try ws.create(.move, .{});
    const it = try ws.create(.turn, .{});
    ws.attach(im, .{ .parent = ie, .link = .{ .body = 0 } });
    ws.attach(it, .{ .parent = ie, .link = .{ .body = 1 } });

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
    rl.setExitKey(.null);
    defer rl.closeWindow();
    rl.setTargetFPS(60);

    var renderer: Renderer = .{ .font = try rl.getFontDefault(), .m = .{} };

    var lay: Layout = .{};
    defer lay.deinit(gpa);
    var debug = false;
    var editor: Editor = .{};

    while (!rl.windowShouldClose()) {
        if (rl.isKeyPressed(.f1)) debug = !debug;
        editor.update(&ws, &lay, renderer.m);

        try lay.compute(gpa, &ws, renderer.m, renderer.measure());

        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.{ .r = 245, .g = 245, .b = 245, .a = 255 });

        {
            rl.beginMode2D(editor.renderCamera());
            defer rl.endMode2D();

            render.drawGrid(editor.camera);
            renderer.drawWorkspace(&ws, &lay);
            if (editor.hovered) |id| renderer.drawHover(&lay, id, editor.camera.zoom);
            if (editor.snap) |t| renderer.drawSnap(&lay, t, editor.camera.zoom);
            if (debug) {
                renderer.drawDebug(&ws, &lay, editor.camera.zoom);
                rl.drawCircleV(editor.mouse_world, 4 / editor.camera.zoom, .red);
            }
        }

        if (editor.dragged() != null) render.drawTrash(editor_mod.trash_w, editor.over_trash);

        rl.drawFPS(10, 10);
        rl.drawText("F1: debug overlay", 10, 30, 10, .dark_gray);

        var buf: [32]u8 = undefined;
        const zoom_text = std.mem.printSentinel(&buf, "zoom {d}%", .{@round(editor.camera.zoom * 100)}, 0) catch "";
        rl.drawText(zoom_text, 10, 44, 10, .dark_gray);
    }
}

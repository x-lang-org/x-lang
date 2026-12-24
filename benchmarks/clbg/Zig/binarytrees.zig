// CLBG benchmark: binary-trees (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

const Node = struct {
    left: ?*Node,
    right: ?*Node,
};

fn makeTree(depth: usize, alloc: std.mem.Allocator) !*Node {
    const node = try alloc.create(Node);
    if (depth == 0) {
        node.* = .{ .left = null, .right = null };
    } else {
        const left = try makeTree(depth - 1, alloc);
        const right = try makeTree(depth - 1, alloc);
        node.* = .{ .left = left, .right = right };
    }
    return node;
}

fn deleteTree(node: *Node, alloc: std.mem.Allocator) void {
    if (node.left) |left| {
        deleteTree(left, alloc);
        deleteTree(node.right.?, alloc);
    }
    alloc.destroy(node);
}

fn itemCheck(node: *Node) i64 {
    if (node.left == null) return 1;
    return 1 + itemCheck(node.left.?) + itemCheck(node.right.?);
}

fn parseArg(init: std.process.Init, default: usize) usize {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return default;
    if (args.len > 1) return std.fmt.parseInt(usize, args[1], 10) catch default;
    return default;
}

pub fn main(init: std.process.Init) !void {
    const n = parseArg(init, 18);
    const min_depth: usize = 4;
    const max_depth = if (min_depth + 2 > n) min_depth + 2 else n;
    const stretch_depth = max_depth + 1;

    const alloc = init.gpa;

    var out_buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;

    const stretch = try makeTree(stretch_depth, alloc);
    try out.print("stretch tree of depth {d}\t check: {d}\n", .{ stretch_depth, itemCheck(stretch) });
    deleteTree(stretch, alloc);

    const long_lived = try makeTree(max_depth, alloc);

    var depth = min_depth;
    while (depth <= max_depth) : (depth += 2) {
        const iterations = @as(i64, 1) << @intCast(max_depth - depth + min_depth);
        var check: i64 = 0;
        var i: i64 = 1;
        while (i <= iterations) : (i += 1) {
            const temp = try makeTree(depth, alloc);
            check += itemCheck(temp);
            deleteTree(temp, alloc);
        }
        try out.print("{d}\t trees of depth {d}\t check: {d}\n", .{ iterations, depth, check });
    }

    try out.print("long lived tree of depth {d}\t check: {d}\n", .{ max_depth, itemCheck(long_lived) });
    deleteTree(long_lived, alloc);
    try out.flush();
}

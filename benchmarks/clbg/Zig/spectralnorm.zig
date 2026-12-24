// CLBG benchmark: spectral-norm (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

fn evalA(i: usize, j: usize) usize {
    return ((i + j) * (i + j + 1) / 2 + i + 1);
}

fn multAv(v: []const f64, out: []f64, n: usize) void {
    for (0..n) |i| {
        var sum: f64 = 0.0;
        for (0..n) |j| {
            sum += v[j] / @as(f64, @floatFromInt(evalA(i, j)));
        }
        out[i] = sum;
    }
}

fn multAtv(v: []const f64, out: []f64, n: usize) void {
    for (0..n) |i| {
        var sum: f64 = 0.0;
        for (0..n) |j| {
            sum += v[j] / @as(f64, @floatFromInt(evalA(j, i)));
        }
        out[i] = sum;
    }
}

fn multAtAv(v: []const f64, out: []f64, tmp: []f64, n: usize) void {
    multAv(v, tmp, n);
    multAtv(tmp, out, n);
}

fn dot(a: []const f64, b: []const f64, n: usize) f64 {
    var sum: f64 = 0.0;
    for (0..n) |i| {
        sum += a[i] * b[i];
    }
    return sum;
}

fn parseArg(init: std.process.Init, default: usize) usize {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return default;
    if (args.len > 1) return std.fmt.parseInt(usize, args[1], 10) catch default;
    return default;
}

pub fn main(init: std.process.Init) !void {
    const n = parseArg(init, 1000);
    const alloc = init.gpa;
    const u = try alloc.alloc(f64, n);
    defer alloc.free(u);
    const v = try alloc.alloc(f64, n);
    defer alloc.free(v);
    const tmp = try alloc.alloc(f64, n);
    defer alloc.free(tmp);
    for (0..n) |i| {
        u[i] = 1.0;
        v[i] = 0.0;
        tmp[i] = 0.0;
    }
    for (0..10) |_| {
        multAtAv(u, v, tmp, n);
        multAtAv(v, u, tmp, n);
    }
    const answer = @sqrt(dot(u, v, n) / dot(v, v, n));
    var out_buf: [256]u8 = undefined;
    var writer = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &writer.interface;
    try out.print("{d:.9}\n", .{answer});
    try out.flush();
}

// CLBG benchmark: fannkuch-redux (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

const Result = struct {
    checksum: i64,
    max_flips: i64,
};

fn fannkuch(n: usize, alloc: std.mem.Allocator) !Result {
    const perm = try alloc.alloc(i32, n);
    defer alloc.free(perm);
    const perm1 = try alloc.alloc(i32, n);
    defer alloc.free(perm1);
    const count = try alloc.alloc(i32, n);
    defer alloc.free(count);

    for (0..n) |i| {
        perm1[i] = @intCast(i);
        count[i] = 0;
        perm[i] = 0;
    }

    var max_flips_count: i64 = 0;
    var perm_count: i64 = 0;
    var checksum: i64 = 0;
    var r = n;

    while (true) {
        while (r != 1) {
            count[r - 1] = @intCast(r);
            r -= 1;
        }
        for (0..n) |i| {
            perm[i] = perm1[i];
        }
        var flips_count: i64 = 0;
        var k = perm[0];
        while (k != 0) {
            const k2: usize = @intCast((k + 1) >> 1);
            var i: usize = 0;
            while (i < k2) : (i += 1) {
                const ki: usize = @intCast(k - @as(i32, @intCast(i)));
                std.mem.swap(i32, &perm[i], &perm[ki]);
            }
            flips_count += 1;
            k = perm[0];
        }
        if (flips_count > max_flips_count) max_flips_count = flips_count;
        if (@mod(perm_count, 2) == 0) {
            checksum += flips_count;
        } else {
            checksum -= flips_count;
        }

        while (true) {
            if (r == n) return .{ .checksum = checksum, .max_flips = max_flips_count };
            const perm0 = perm1[0];
            var i: usize = 0;
            while (i < r) : (i += 1) {
                perm1[i] = perm1[i + 1];
            }
            perm1[r] = perm0;
            count[r] -= 1;
            if (count[r] > 0) break;
            r += 1;
        }
        perm_count += 1;
    }
}

fn parseArg(init: std.process.Init, default: usize) usize {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return default;
    if (args.len > 1) return std.fmt.parseInt(usize, args[1], 10) catch default;
    return default;
}

pub fn main(init: std.process.Init) !void {
    const n = parseArg(init, 10);
    const result = try fannkuch(n, init.gpa);

    var out_buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;
    try out.print("{d}\nPfannkuchen({d}) = {d}\n", .{ result.checksum, n, result.max_flips });
    try out.flush();
}

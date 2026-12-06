// surface.zig — Zig reference for the voxel surface kernel.
//
// Mirrors c/surface.c: ~75% solid by low-bit masking, six-face exposure count
// per solid voxel, per-slice checksum folding. Integer-only.
const std = @import("std");

const N: usize = 128;
const CELLS: usize = N * N * N;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var solid: [*]u8 = undefined;

fn mix64(z0: u64) u64 {
    var z = z0;
    z ^= z >> 30;
    z *%= 0xbf58476d1ce4e5b9;
    z ^= z >> 27;
    z *%= 0x94d049bb133111eb;
    z ^= z >> 31;
    return z;
}

fn hashAdd(h: u64, v: u64) u64 {
    return mix64(h ^ v);
}

inline fn solidAt(x: i32, y: i32, z: i32) bool {
    if (x < 0 or y < 0 or z < 0 or x >= N or y >= N or z >= N) return false;
    const i = (@as(usize, @intCast(x)) * N + @as(usize, @intCast(y))) * N + @as(usize, @intCast(z));
    return solid[i] != 0;
}

fn run() u64 {
    var h: u64 = 0;
    var total: u64 = 0;
    var x: i32 = 0;
    while (x < N) : (x += 1) {
        var slice: u64 = 0;
        var y: i32 = 0;
        while (y < N) : (y += 1) {
            var z: i32 = 0;
            while (z < N) : (z += 1) {
                if (!solidAt(x, y, z)) continue;
                if (!solidAt(x - 1, y, z)) slice += 1;
                if (!solidAt(x + 1, y, z)) slice += 1;
                if (!solidAt(x, y - 1, z)) slice += 1;
                if (!solidAt(x, y + 1, z)) slice += 1;
                if (!solidAt(x, y, z - 1)) slice += 1;
                if (!solidAt(x, y, z + 1)) slice += 1;
            }
        }
        total += slice;
        h = hashAdd(h, slice);
    }
    return hashAdd(h, total);
}

pub fn main() void {
    solid = @as([*]u8, @ptrCast(@alignCast(x_alloc_bytes(CELLS))));
    var i: usize = 0;
    while (i < CELLS) : (i += 1) {
        solid[i] = if ((mix64(i) & 3) != 0) 1 else 0;
    }

    // Fixed repetition count, matching the other lanes' harness default.
    const reps: u32 = 5;
    var checksum = run();
    var best: i64 = std.math.maxInt(i64);
    var total: i64 = 0;
    var r: u32 = 0;
    while (r < reps) : (r += 1) {
        const t0 = x_now_ns();
        checksum = run();
        const t1 = x_now_ns();
        const dt = t1 - t0;
        if (dt < best) best = dt;
        total += dt;
    }
    _ = printf("surface %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

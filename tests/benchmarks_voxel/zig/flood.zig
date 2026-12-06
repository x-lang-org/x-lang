// flood.zig — Zig reference for the voxel flood kernel.
//
// Mirrors c/flood.c: 6-connected BFS labelling of a 128^3 grid at 30% fill
// in a fixed neighbour order, folding label and component size.
const std = @import("std");

const N: usize = 128;
const CELLS: usize = N * N * N;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var solid: [*]u8 = undefined;
var queue: [*]u32 = undefined;
var label: [*]u32 = undefined;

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

fn run() u64 {
    var i: usize = 0;
    while (i < CELLS) : (i += 1) label[i] = 0;
    var h: u64 = 0;
    var next_label: u32 = 0;
    var seed: usize = 0;
    while (seed < CELLS) : (seed += 1) {
        if (solid[seed] == 0 or label[seed] != 0) continue;
        next_label += 1;
        label[seed] = next_label;
        var qhead: usize = 0;
        var qtail: usize = 0;
        queue[qtail] = @intCast(seed);
        qtail += 1;
        var count: u32 = 0;
        while (qhead < qtail) {
            const cell: u32 = queue[qhead];
            qhead += 1;
            count += 1;
            const z: u32 = @intCast(cell % N);
            const y: u32 = @intCast((cell / N) % N);
            const x: u32 = @intCast(cell / (N * N));
            var nb: [6]u32 = undefined;
            nb[0] = if (x > 0) cell - @as(u32, N * N) else @intCast(CELLS);
            nb[1] = if (x + 1 < N) cell + @as(u32, N * N) else @intCast(CELLS);
            nb[2] = if (y > 0) cell - @as(u32, N) else @intCast(CELLS);
            nb[3] = if (y + 1 < N) cell + @as(u32, N) else @intCast(CELLS);
            nb[4] = if (z > 0) cell - 1 else @intCast(CELLS);
            nb[5] = if (z + 1 < N) cell + 1 else @intCast(CELLS);
            var k: usize = 0;
            while (k < 6) : (k += 1) {
                const c = nb[k];
                if (c < CELLS and solid[c] != 0 and label[c] == 0) {
                    label[c] = next_label;
                    queue[qtail] = c;
                    qtail += 1;
                }
            }
        }
        h = hashAdd(h, (@as(u64, next_label) << 32) | (count & 0xffffffff));
    }
    return hashAdd(h, next_label);
}

pub fn main() void {
    solid = @as([*]u8, @ptrCast(@alignCast(x_alloc_bytes(CELLS))));
    queue = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(CELLS * @sizeOf(u32)))));
    label = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(CELLS * @sizeOf(u32)))));
    var i: usize = 0;
    while (i < CELLS) : (i += 1) {
        solid[i] = if ((mix64(i) & 255) < 77) 1 else 0;
    }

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
    _ = printf("flood %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

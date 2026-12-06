// mips.zig — Zig reference for the voxel mips kernel.
//
// Mirrors c/mips.c: 512 chunks of 32^3 voxel material, per-row 32-bit words
// and 4^3 mip bitsets, then popcount folding. Integer-only.
const std = @import("std");

const CHUNKS: usize = 512;
const DIM: usize = 32;
const VOXELS: usize = DIM * DIM * DIM;
const ROWS: usize = DIM * DIM;
const MIP_DIM: usize = DIM / 4;
const MIP_WORDS: usize = MIP_DIM * MIP_DIM * MIP_DIM / 64;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var mat: [*]u8 = undefined;
var rows: [*]u32 = undefined;
var mip: [*]u64 = undefined;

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

fn popcount32(v0: u32) u32 {
    var v = v0;
    v = v - ((v >> 1) & 0x55555555);
    v = (v & 0x33333333) + ((v >> 2) & 0x33333333);
    v = (v + (v >> 4)) & 0x0F0F0F0F;
    return (v *% 0x01010101) >> 24;
}

fn popcount64(v0: u64) u32 {
    var v = v0;
    v = v - ((v >> 1) & 0x5555555555555555);
    v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333);
    v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F;
    return @intCast((v *% 0x0101010101010101) >> 56);
}

fn run() u64 {
    var h: u64 = 0;
    var c: usize = 0;
    while (c < CHUNKS) : (c += 1) {
        const mbase = mat + c * VOXELS;
        const rbase = rows + c * ROWS;
        const mbase2 = mip + c * MIP_WORDS;
        var i: usize = 0;
        while (i < MIP_WORDS) : (i += 1) mbase2[i] = 0;
        var z: usize = 0;
        while (z < DIM) : (z += 1) {
            var y: usize = 0;
            while (y < DIM) : (y += 1) {
                const row = mbase + (z * DIM + y) * DIM;
                var word: u32 = 0;
                var x: usize = 0;
                while (x < DIM) : (x += 1) {
                    if (row[x] != 0) word |= @as(u32, 1) << @as(u5, @intCast(x));
                }
                rbase[z * DIM + y] = word;
                if (word == 0) continue;
                var bx: usize = 0;
                while (bx < MIP_DIM) : (bx += 1) {
                    if (((word >> @as(u5, @intCast(bx * 4)) & 0xf)) == 0) continue;
                    const bit = ((z / 4) * MIP_DIM + (y / 4)) * MIP_DIM + bx;
                    mbase2[bit >> 6] |= @as(u64, 1) << @as(u6, @intCast(bit & 63));
                }
            }
        }
        var solid: u32 = 0;
        var blocks: u32 = 0;
        i = 0;
        while (i < ROWS) : (i += 1) solid += popcount32(rbase[i]);
        i = 0;
        while (i < MIP_WORDS) : (i += 1) blocks += popcount64(mbase2[i]);
        h = hashAdd(h, (@as(u64, solid) << 32) | blocks);
    }
    return h;
}

pub fn main() void {
    mat = @as([*]u8, @ptrCast(@alignCast(x_alloc_bytes(CHUNKS * VOXELS))));
    rows = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(CHUNKS * ROWS * @sizeOf(u32)))));
    mip = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(CHUNKS * MIP_WORDS * @sizeOf(u64)))));
    var i: usize = 0;
    while (i < CHUNKS * VOXELS) : (i += 1) {
        mat[i] = if ((mix64(@as(u64, i) ^ 0x3ea) & 3) == 0) 1 else 0;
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
    _ = printf("mips %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

// islands.zig — Zig reference for the voxel islands kernel.
//
// Mirrors c/islands.c: path-halving union-find over 524288 contacts between
// 65536 bodies; roots are the lowest slot in each component, and sizes fold
// into the checksum.
const std = @import("std");

const BODIES: usize = 65536;
const CONTACTS: usize = 524288;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var parent: [*]u32 = undefined;
var pair: [*]u32 = undefined;
var size: [*]u32 = undefined;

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

fn find(x0: u32) u32 {
    var x = x0;
    while (parent[x] != x) {
        parent[x] = parent[parent[x]];
        x = parent[x];
    }
    return x;
}

fn run() u64 {
    var i: usize = 0;
    while (i < BODIES) : (i += 1) parent[i] = @intCast(i);
    var c: usize = 0;
    while (c < CONTACTS) : (c += 1) {
        const a = pair[c * 2];
        const b = pair[c * 2 + 1];
        const ra = find(a);
        const rb = find(b);
        if (ra == rb) continue;
        if (ra < rb) parent[rb] = ra else parent[ra] = rb;
    }
    i = 0;
    while (i < BODIES) : (i += 1) size[i] = 0;
    i = 0;
    while (i < BODIES) : (i += 1) {
        const r = find(@intCast(i));
        size[r] += 1;
    }
    var h: u64 = 0;
    var labeled: u64 = 0;
    i = 0;
    while (i < BODIES) : (i += 1) {
        if (size[i] != 0) {
            h = hashAdd(h, (@as(u64, @intCast(i)) << 32) | size[i]);
            labeled += 1;
        }
    }
    return hashAdd(h, labeled);
}

pub fn main() void {
    parent = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(u32)))));
    pair = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * 2 * @sizeOf(u32)))));
    size = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(u32)))));
    var i: usize = 0;
    while (i < CONTACTS) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x15a11);
        pair[i * 2] = @truncate(h & (BODIES - 1));
        pair[i * 2 + 1] = @truncate((h >> 32) & (BODIES - 1));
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
    _ = printf("islands %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

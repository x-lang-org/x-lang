// colour.zig — Zig reference for the voxel colour kernel.
//
// Mirrors c/colour.c: incidence table over 524288 contacts, greedy colouring
// by slot order with the smallest unused neighbour colour, per-colour counts.
const std = @import("std");

const BODIES: usize = 65536;
const CONTACTS: usize = 524288;
const MAX_COLOURS: usize = 16;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var pair: [*]u32 = undefined;
var inc_start: [*]u32 = undefined;
var inc: [*]u32 = undefined;
var colour: [*]u32 = undefined;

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
    while (i < BODIES) : (i += 1) colour[i] = std.math.maxInt(u32);
    var h: u64 = 0;
    var b: usize = 0;
    while (b < BODIES) : (b += 1) {
        var used: u32 = 0;
        var e = inc_start[b];
        while (e < inc_start[b + 1]) : (e += 1) {
            const nb = inc[e];
            const c = colour[nb];
            if (c != std.math.maxInt(u32) and c < 32) used |= @as(u32, 1) << @as(u5, @intCast(c));
        }
        var c: u32 = 0;
        while ((used & (@as(u32, 1) << @as(u5, @intCast(c)))) != 0) c += 1;
        colour[b] = c;
        if (c >= MAX_COLOURS) {
            h = hashAdd(h, 0x80000000 | @as(u64, @intCast(b)));
        }
    }
    var counts: [MAX_COLOURS]u32 = undefined;
    for (&counts) |*x| x.* = 0;
    b = 0;
    while (b < BODIES) : (b += 1) {
        if (colour[b] < MAX_COLOURS) counts[colour[b]] += 1;
    }
    var k: usize = 0;
    while (k < MAX_COLOURS) : (k += 1) {
        h = hashAdd(h, (@as(u64, @intCast(k)) << 32) | counts[k]);
    }
    return h;
}

pub fn main() void {
    pair = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * 2 * @sizeOf(u32)))));
    inc_start = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes((BODIES + 1) * @sizeOf(u32)))));
    inc = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * 2 * @sizeOf(u32)))));
    colour = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(u32)))));
    var i: usize = 0;
    while (i < CONTACTS) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0xc0f1e);
        pair[i * 2] = @truncate(h & (BODIES - 1));
        pair[i * 2 + 1] = @truncate((h >> 32) & (BODIES - 1));
    }
    i = 0;
    while (i <= BODIES) : (i += 1) inc_start[i] = 0;
    var c: usize = 0;
    while (c < CONTACTS) : (c += 1) {
        inc_start[pair[c * 2] + 1] += 1;
        inc_start[pair[c * 2 + 1] + 1] += 1;
    }
    i = 1;
    while (i <= BODIES) : (i += 1) inc_start[i] += inc_start[i - 1];
    var fill: [*]u32 = @as([*]u32, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(u32)))));
    i = 0;
    while (i < BODIES) : (i += 1) fill[i] = inc_start[i];
    c = 0;
    while (c < CONTACTS) : (c += 1) {
        const a = pair[c * 2];
        const b = pair[c * 2 + 1];
        inc[fill[a]] = b;
        fill[a] += 1;
        inc[fill[b]] = a;
        fill[b] += 1;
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
    _ = printf("colour %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

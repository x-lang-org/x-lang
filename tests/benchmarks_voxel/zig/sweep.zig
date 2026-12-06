// sweep.zig — Zig reference for the voxel sweep kernel.
// Mirrors c/sweep.c: stable merge sort by lo_x, then the sweep overlap count
// on y/z with the same tie order.
const std = @import("std");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BOXES: usize = 16384;

var lo_x: [*]f64 = undefined;
var lo_y: [*]f64 = undefined;
var lo_z: [*]f64 = undefined;
var hi_x: [*]f64 = undefined;
var hi_y: [*]f64 = undefined;
var hi_z: [*]f64 = undefined;
var order: [*]i32 = undefined;
var tmp: [*]i32 = undefined;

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

fn mergeSort(idx: [*]i32, t: [*]i32, n: usize) void {
    if (n <= 1) return;
    const mid = n / 2;
    mergeSort(idx, t, mid);
    mergeSort(idx + mid, t + mid, n - mid);
    var i: usize = 0;
    var j: usize = mid;
    var k: usize = 0;
    while (i < mid and j < n) {
        if (lo_x[@intCast(idx[i])] <= lo_x[@intCast(idx[j])]) {
            t[k] = idx[i];
            i += 1;
        } else {
            t[k] = idx[j];
            j += 1;
        }
        k += 1;
    }
    while (i < mid) : (i += 1) {
        t[k] = idx[i];
        k += 1;
    }
    while (j < n) : (j += 1) {
        t[k] = idx[j];
        k += 1;
    }
    var m: usize = 0;
    while (m < n) : (m += 1) idx[m] = t[m];
}

fn run() u64 {
    var i: usize = 0;
    while (i < BOXES) : (i += 1) order[i] = @intCast(i);
    mergeSort(order, tmp, BOXES);
    var h: u64 = 0;
    var overlaps: u64 = 0;
    var a: usize = 0;
    while (a < BOXES) : (a += 1) {
        const ia: usize = @intCast(order[a]);
        var b: usize = a + 1;
        while (b < BOXES) : (b += 1) {
            const ib: usize = @intCast(order[b]);
            if (lo_x[ib] > hi_x[ia]) break;
            if (lo_y[ib] <= hi_y[ia] and hi_y[ib] >= lo_y[ia] and
                lo_z[ib] <= hi_z[ia] and hi_z[ib] >= lo_z[ia])
            {
                overlaps += 1;
                if ((overlaps & 1023) == 0) {
                    h = hashAdd(h, (@as(u64, @intCast(ia)) << 32) | @as(u64, @intCast(ib)));
                }
            }
        }
    }
    h = hashAdd(h, overlaps);
    i = 0;
    while (i < BOXES) : (i += 1024) h = hashAdd(h, @intCast(order[i]));
    return h;
}

pub fn main() void {
    lo_x = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    lo_y = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    lo_z = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    hi_x = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    hi_y = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    hi_z = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    order = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(i32)))));
    tmp = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(i32)))));
    var i: usize = 0;
    while (i < BOXES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x5e57);
        const cx = @as(f64, @floatFromInt(h & 1023)) * 0.25;
        const cy = @as(f64, @floatFromInt((h >> 10) & 1023)) * 0.25;
        const cz = @as(f64, @floatFromInt((h >> 20) & 1023)) * 0.25;
        const ex = 0.25 + @as(f64, @floatFromInt((h >> 30) & 31)) * 0.125;
        const ey = 0.25 + @as(f64, @floatFromInt((h >> 35) & 31)) * 0.125;
        const ez = 0.25 + @as(f64, @floatFromInt((h >> 40) & 31)) * 0.125;
        lo_x[i] = cx - ex;
        hi_x[i] = cx + ex;
        lo_y[i] = cy - ey;
        hi_y[i] = cy + ey;
        lo_z[i] = cz - ez;
        hi_z[i] = cz + ez;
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
    _ = printf("sweep %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

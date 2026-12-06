// raycast.zig — Zig reference for the voxel raycast kernel.
// Mirrors c/raycast.c: 1024 rays against 1024 oriented boxes, slab test in the
// local frame, closest positive hit wins.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BOXES: usize = 1024;
const RAYS: usize = 1024;

var centre: [*]vm.Vec3 = undefined;
var half: [*]vm.Vec3 = undefined;
var basis: [*]vm.Basis = undefined;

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

fn f64bits(d: f64) u64 {
    return @as(u64, @bitCast(d));
}

fn slabHit(origin: vm.Vec3, dir: vm.Vec3, c: vm.Vec3, hf: vm.Vec3, b: vm.Basis, t_hit: *f64) bool {
    const o = vm.vsub(origin, c);
    const lo = vm.v3(
        b.x.x * o.x + b.y.x * o.y + b.z.x * o.z,
        b.x.y * o.x + b.y.y * o.y + b.z.y * o.z,
        b.x.z * o.x + b.y.z * o.y + b.z.z * o.z,
    );
    const ld = vm.v3(
        b.x.x * dir.x + b.y.x * dir.y + b.z.x * dir.z,
        b.x.y * dir.x + b.y.y * dir.y + b.z.y * dir.z,
        b.x.z * dir.x + b.y.z * dir.y + b.z.z * dir.z,
    );
    var tmin: f64 = -1e30;
    var tmax: f64 = 1e30;
    var axis: usize = 0;
    while (axis < 3) : (axis += 1) {
        const d = if (axis == 0) ld.x else if (axis == 1) ld.y else ld.z;
        const o_axis = if (axis == 0) lo.x else if (axis == 1) lo.y else lo.z;
        const h = if (axis == 0) hf.x else if (axis == 1) hf.y else hf.z;
        if (d > -1e-9 and d < 1e-9) {
            if (o_axis < -h or o_axis > h) return false;
        } else {
            var t1 = (-h - o_axis) / d;
            var t2 = (h - o_axis) / d;
            if (t1 > t2) {
                const tmp = t1;
                t1 = t2;
                t2 = tmp;
            }
            if (t1 > tmin) tmin = t1;
            if (t2 < tmax) tmax = t2;
            if (tmin > tmax) return false;
        }
    }
    if (tmax < 0.0) return false;
    t_hit.* = if (tmin < 0.0) 0.0 else tmin;
    return true;
}

fn run() u64 {
    var h: u64 = 0;
    var hits: u64 = 0;
    var misses: u64 = 0;
    var i: usize = 0;
    while (i < RAYS) : (i += 1) {
        const hh = mix64(@as(u64, i) ^ 0x9e5);
        const origin = vm.v3(
            @as(f64, @floatFromInt(hh & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 8) & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 16) & 255)) - 128.0,
        );
        const dir = vm.vnorm(vm.v3(
            @as(f64, @floatFromInt((hh >> 24) & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 32) & 255)) - 128.0,
            @as(f64, @floatFromInt((hh >> 40) & 255)) - 128.0,
        ));
        var best: f64 = 1e30;
        var best_idx: i64 = -1;
        var b: usize = 0;
        while (b < BOXES) : (b += 1) {
            var t: f64 = 0.0;
            if (slabHit(origin, dir, centre[b], half[b], basis[b], &t) and t < best) {
                best = t;
                best_idx = @intCast(b);
            }
        }
        if (best_idx >= 0) {
            hits += 1;
            h = hashAdd(h, (@as(u64, @intCast(best_idx)) << 32) | i);
            h = hashAdd(h, f64bits(best));
        } else {
            misses += 1;
        }
    }
    return hashAdd(h, (hits << 32) | misses);
}

pub fn main() void {
    centre = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Vec3)))));
    half = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Vec3)))));
    basis = @as([*]vm.Basis, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Basis)))));
    var i: usize = 0;
    while (i < BOXES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x5ab7);
        centre[i] = vm.v3(
            @as(f64, @floatFromInt(h & 255)) * 0.5 - 64.0,
            @as(f64, @floatFromInt((h >> 8) & 255)) * 0.5 - 64.0,
            @as(f64, @floatFromInt((h >> 16) & 255)) * 0.5 - 64.0,
        );
        half[i] = vm.v3(
            0.5 + @as(f64, @floatFromInt((h >> 24) & 63)) * 0.25,
            0.5 + @as(f64, @floatFromInt((h >> 30) & 63)) * 0.25,
            0.5 + @as(f64, @floatFromInt((h >> 36) & 63)) * 0.25,
        );
        const q = vm.qnorm(vm.q4(
            @as(f64, @floatFromInt((h >> 42) & 63)) / 63.0 - 0.5,
            @as(f64, @floatFromInt((h >> 48) & 63)) / 63.0 - 0.5,
            @as(f64, @floatFromInt((h >> 54) & 63)) / 63.0 - 0.5,
            0.75,
        ));
        basis[i] = vm.basisFromQuat(q);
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
    _ = printf("raycast %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

// solve.zig — Zig reference for the voxel solve kernel.
// Mirrors c/solve.c: 8 frames × 4 substeps of sequential impulses over 16384
// contacts on 4096 bodies, with anchor integration and per-frame velocity sums.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BODIES: usize = 4096;
const CONTACTS: usize = 16384;
const FRAMES: usize = 8;
const SUBSTEPS: usize = 4;

var velocity: [*]vm.Vec3 = undefined;
var mass: [*]f64 = undefined;
var normal: [*]vm.Vec3 = undefined;
var pair: [*]i32 = undefined;
var anchor: [*]vm.Vec3 = undefined;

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

fn run() u64 {
    var i: usize = 0;
    while (i < BODIES) : (i += 1) velocity[i] = vm.v3(0.0, 0.0, 0.0);
    var h: u64 = 0;
    var frame: usize = 0;
    while (frame < FRAMES) : (frame += 1) {
        var sub: usize = 0;
        while (sub < SUBSTEPS) : (sub += 1) {
            var c: usize = 0;
            while (c < CONTACTS) : (c += 1) {
                const a: usize = @intCast(pair[c * 2]);
                const b: usize = @intCast(pair[c * 2 + 1]);
                const n = normal[c];
                const rel = vm.vsub(velocity[b], velocity[a]);
                const vn = vm.vdot(rel, n);
                if (vn >= 0.0) continue;
                const j = -vn / (1.0 / mass[a] + 1.0 / mass[b]);
                const imp = vm.vscale(n, j);
                velocity[a] = vm.vsub(velocity[a], vm.vscale(imp, 1.0 / mass[a]));
                velocity[b] = vm.vadd(velocity[b], vm.vscale(imp, 1.0 / mass[b]));
            }
            i = 0;
            while (i < BODIES) : (i += 1) {
                anchor[i] = vm.vadd(anchor[i], vm.vscale(velocity[i], 0.25 / @as(f64, @floatFromInt(SUBSTEPS))));
            }
        }
        var vsum: f64 = 0.0;
        i = 0;
        while (i < BODIES) : (i += 1) vsum += vm.vdot(velocity[i], velocity[i]);
        h = hashAdd(h, f64bits(vsum));
        const v = velocity[frame % BODIES];
        h = hashAdd(h, f64bits(v.x));
        h = hashAdd(h, f64bits(anchor[frame % BODIES].y));
    }
    return h;
}

pub fn main() void {
    velocity = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    mass = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(f64)))));
    normal = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * @sizeOf(vm.Vec3)))));
    pair = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * 2 * @sizeOf(i32)))));
    anchor = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    var i: usize = 0;
    while (i < BODIES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x501e);
        velocity[i] = vm.v3(0.0, 0.0, 0.0);
        mass[i] = 1.0 + @as(f64, @floatFromInt(h & 15)) * 0.125;
        anchor[i] = vm.v3(
            @as(f64, @floatFromInt(h & 63)) * 0.5,
            @as(f64, @floatFromInt((h >> 6) & 63)) * 0.5,
            @as(f64, @floatFromInt((h >> 12) & 63)) * 0.5,
        );
    }
    var c: usize = 0;
    while (c < CONTACTS) : (c += 1) {
        const h = mix64(@as(u64, c) ^ 0xc07);
        pair[c * 2] = @intCast(h & (BODIES - 1));
        pair[c * 2 + 1] = @intCast((h >> 12) & (BODIES - 1));
        normal[c] = vm.vnorm(vm.v3(
            @as(f64, @floatFromInt((h >> 24) & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 32) & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 40) & 255)) - 128.0,
        ));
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
    _ = printf("solve %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

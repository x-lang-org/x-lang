// wide.zig — Zig reference for the voxel wide kernel.
// Mirrors c/wide.c: 4 steps of the 8-lane contact solver over 8192 bundled
// bodies and 12288 coloured contacts, restoring velocities and impulses each
// repetition.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BODIES: usize = 8192;
const CONTACTS: usize = 12288;
const STEPS: usize = 4;
const LANES: usize = 8;

var vel: [*]vm.Vec3 = undefined;
var mass: [*]f64 = undefined;
var normal: [*]vm.Vec3 = undefined;
var impulse: [*]vm.Vec3 = undefined;
var pair: [*]i32 = undefined;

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
    while (i < BODIES) : (i += 1) {
        const hb = mix64(@as(u64, i) ^ 0x3ab1);
        vel[i] = vm.v3(
            @as(f64, @floatFromInt(hb & 7)) * 0.01,
            -0.5 - @as(f64, @floatFromInt((hb >> 3) & 7)) * 0.05,
            0.0,
        );
    }
    var c: usize = 0;
    while (c < CONTACTS) : (c += 1) impulse[c] = vm.v3(0.0, 0.0, 0.0);
    var h: u64 = 0;
    var step: usize = 0;
    while (step < STEPS) : (step += 1) {
        const bundles = CONTACTS / LANES;
        var sub: usize = 0;
        while (sub < 4) : (sub += 1) {
            var b: usize = 0;
            while (b < bundles) : (b += 1) {
                var lane_j: [LANES]f64 = undefined;
                var lane_n: [LANES]vm.Vec3 = undefined;
                var lane_a: [LANES]usize = undefined;
                var lane_b: [LANES]usize = undefined;
                var l: usize = 0;
                while (l < LANES) : (l += 1) {
                    const cc = b * LANES + l;
                    const a: usize = @intCast(pair[cc * 2]);
                    const bb: usize = @intCast(pair[cc * 2 + 1]);
                    lane_a[l] = a;
                    lane_b[l] = bb;
                    lane_n[l] = normal[cc];
                    const rel = vm.vsub(vel[bb], vel[a]);
                    const vn = vm.vdot(rel, lane_n[l]);
                    lane_j[l] = if (vn < 0.0) -vn / (1.0 / mass[a] + 1.0 / mass[bb]) else 0.0;
                }
                l = 0;
                while (l < LANES) : (l += 1) {
                    const cc = b * LANES + l;
                    const imp = vm.vscale(lane_n[l], lane_j[l]);
                    impulse[cc] = vm.vadd(impulse[cc], imp);
                    const a = lane_a[l];
                    const bb = lane_b[l];
                    vel[a] = vm.vsub(vel[a], vm.vscale(imp, 1.0 / mass[a]));
                    vel[bb] = vm.vadd(vel[bb], vm.vscale(imp, 1.0 / mass[bb]));
                }
                l = 0;
                while (l < LANES) : (l += 1) {
                    const a = lane_a[l];
                    const bb = lane_b[l];
                    const rel = vm.vsub(vel[bb], vel[a]);
                    const vn = vm.vdot(rel, lane_n[l]);
                    if (vn < 0.0) {
                        const j = -vn * 0.1 / (1.0 / mass[a] + 1.0 / mass[bb]);
                        const imp = vm.vscale(lane_n[l], j);
                        vel[a] = vm.vsub(vel[a], vm.vscale(imp, 1.0 / mass[a]));
                        vel[bb] = vm.vadd(vel[bb], vm.vscale(imp, 1.0 / mass[bb]));
                    }
                }
            }
        }
        var vsum: f64 = 0.0;
        i = 0;
        while (i < BODIES) : (i += 1) vsum += vm.vdot(vel[i], vel[i]);
        h = hashAdd(h, f64bits(vsum));
        var cc: usize = 0;
        while (cc < CONTACTS) : (cc += 1024) h = hashAdd(h, f64bits(impulse[cc].y));
    }
    return h;
}

pub fn main() void {
    vel = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    mass = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(f64)))));
    normal = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * @sizeOf(vm.Vec3)))));
    impulse = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * @sizeOf(vm.Vec3)))));
    pair = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(CONTACTS * 2 * @sizeOf(i32)))));
    var i: usize = 0;
    while (i < BODIES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x3ab1);
        vel[i] = vm.v3(
            @as(f64, @floatFromInt(h & 7)) * 0.01,
            -0.5 - @as(f64, @floatFromInt((h >> 3) & 7)) * 0.05,
            0.0,
        );
        mass[i] = 1.0 + @as(f64, @floatFromInt(h & 7)) * 0.25;
    }
    var c: usize = 0;
    while (c < CONTACTS) : (c += 1) {
        const h = mix64(@as(u64, c) ^ 0x3ab2);
        pair[c * 2] = @intCast(h & (BODIES - 1));
        pair[c * 2 + 1] = @intCast((h >> 16) & (BODIES - 1));
        normal[c] = vm.vnorm(vm.v3(
            @as(f64, @floatFromInt((h >> 24) & 63)) - 32.0,
            1.0,
            @as(f64, @floatFromInt((h >> 30) & 63)) - 32.0,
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
    _ = printf("wide %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

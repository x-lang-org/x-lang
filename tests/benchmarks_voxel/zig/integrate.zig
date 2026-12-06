// integrate.zig — Zig reference for the voxel integrate kernel.
// Mirrors c/integrate.c: 32 steps of position/velocity/quaternion integration
// over 65536 bodies, restoring the full initial state each repetition.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BODIES: usize = 65536;
const STEPS: usize = 32;

var pos: [*]vm.Vec3 = undefined;
var vel: [*]vm.Vec3 = undefined;
var rot: [*]vm.Quat = undefined;
var angvel: [*]vm.Vec3 = undefined;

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

fn restore() void {
    var i: usize = 0;
    while (i < BODIES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x1d7);
        pos[i] = vm.v3(
            @as(f64, @floatFromInt(h & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 8) & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 16) & 255)) - 128.0,
        );
        vel[i] = vm.v3(
            @as(f64, @floatFromInt((h >> 24) & 15)) * 0.125,
            @as(f64, @floatFromInt((h >> 28) & 15)) * 0.125,
            @as(f64, @floatFromInt((h >> 32) & 15)) * 0.125,
        );
        rot[i] = vm.qnorm(vm.q4(
            @as(f64, @floatFromInt((h >> 40) & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 48) & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 56) & 15)) / 15.0 - 0.5,
            0.5,
        ));
    }
}

fn run() u64 {
    restore();
    var h: u64 = 0;
    var step: usize = 0;
    while (step < STEPS) : (step += 1) {
        var i: usize = 0;
        while (i < BODIES) : (i += 1) {
            vel[i] = vm.vadd(vel[i], vm.v3(0.0, -9.8 * 0.01, 0.0));
            pos[i] = vm.vadd(pos[i], vm.vscale(vel[i], 0.01));
            const dq = vm.q4(0.5 * angvel[i].x * 0.01, 0.5 * angvel[i].y * 0.01, 0.5 * angvel[i].z * 0.01, 1.0);
            rot[i] = vm.qnorm(vm.qmul(dq, rot[i]));
        }
        var psum: f64 = 0.0;
        i = 0;
        while (i < BODIES) : (i += 1) psum += pos[i].x + pos[i].y + pos[i].z;
        h = hashAdd(h, f64bits(psum));
        const p = pos[step * 2048];
        h = hashAdd(h, f64bits(p.y));
        h = hashAdd(h, f64bits(rot[step * 2048].w));
    }
    return h;
}

pub fn main() void {
    pos = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    vel = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    rot = @as([*]vm.Quat, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Quat)))));
    angvel = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    var i: usize = 0;
    while (i < BODIES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x1d7);
        angvel[i] = vm.v3(
            @as(f64, @floatFromInt((h >> 36) & 7)) * 0.0625,
            @as(f64, @floatFromInt((h >> 44) & 7)) * 0.0625,
            @as(f64, @floatFromInt((h >> 52) & 7)) * 0.0625,
        );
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
    _ = printf("integrate %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

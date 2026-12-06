// transform.zig — Zig reference for the voxel transform kernel.
//
// Mirrors c/transform.c: 8 frames of scene-graph propagation over 65536
// nodes, folding the model-view-projection diagonal by f64 bit pattern.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const NODES: usize = 65536;
const FRAMES: usize = 8;

var rot: [*]vm.Quat = undefined;
var trans: [*]vm.Vec3 = undefined;
var scale: [*]f64 = undefined;
var parent: [*]i32 = undefined;
var world: [*]vm.Mat4 = undefined;
var base_rot: [*]vm.Quat = undefined;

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

fn nodeMatrix(r: vm.Quat, t: vm.Vec3, s: f64) vm.Mat4 {
    const b = vm.basisFromQuat(r);
    var m = vm.matIdentity();
    m.m[0][0] = b.x.x * s;
    m.m[1][1] = b.y.y * s;
    m.m[2][2] = b.z.z * s;
    m.m[0][1] = b.x.y * s;
    m.m[0][2] = b.x.z * s;
    m.m[1][0] = b.y.x * s;
    m.m[1][2] = b.y.z * s;
    m.m[2][0] = b.z.x * s;
    m.m[2][1] = b.z.y * s;
    m.m[3][0] = t.x;
    m.m[3][1] = t.y;
    m.m[3][2] = t.z;
    return m;
}

fn run() u64 {
    var i: usize = 0;
    while (i < NODES) : (i += 1) rot[i] = base_rot[i];
    const eye = vm.v3(0.0, 32.0, 96.0);
    const view = vm.matLookAt(eye, vm.v3(0.0, 0.0, 0.0), vm.v3(0.0, 1.0, 0.0));
    const proj = vm.matPerspective(16.0 / 9.0, 0.875);
    const vp = vm.matMul(proj, view);
    var h: u64 = 0;
    var frame: usize = 0;
    while (frame < FRAMES) : (frame += 1) {
        i = 0;
        while (i < NODES) : (i += 1) {
            const local = nodeMatrix(rot[i], trans[i], scale[i]);
            const pi = parent[i];
            world[i] = if (pi < 0) local else vm.matMul(local, world[@intCast(pi)]);
        }
        i = 0;
        while (i < NODES) : (i += 256) {
            const mvp = vm.matMul(world[i], vp);
            h = hashAdd(h, f64bits(mvp.m[0][0]));
            h = hashAdd(h, f64bits(mvp.m[1][1]));
            h = hashAdd(h, f64bits(mvp.m[2][2]));
            h = hashAdd(h, f64bits(mvp.m[3][3]));
        }
        i = 0;
        while (i < NODES) : (i += 16) {
            rot[i] = vm.qnorm(vm.qmul(rot[i], vm.q4(0.001, 0.002, 0.003, 0.9999)));
        }
    }
    return h;
}

pub fn main() void {
    rot = @as([*]vm.Quat, @ptrCast(@alignCast(x_alloc_bytes(NODES * @sizeOf(vm.Quat)))));
    trans = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(NODES * @sizeOf(vm.Vec3)))));
    scale = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(NODES * @sizeOf(f64)))));
    parent = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(NODES * @sizeOf(i32)))));
    world = @as([*]vm.Mat4, @ptrCast(@alignCast(x_alloc_bytes(NODES * @sizeOf(vm.Mat4)))));
    base_rot = @as([*]vm.Quat, @ptrCast(@alignCast(x_alloc_bytes(NODES * @sizeOf(vm.Quat)))));
    var i: usize = 0;
    while (i < NODES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x7fa3);
        rot[i] = vm.qnorm(vm.q4(
            @as(f64, @floatFromInt(h & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 8) & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 16) & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 24) & 255)) / 255.0 - 0.5,
        ));
        trans[i] = vm.v3(
            @as(f64, @floatFromInt((h >> 32) & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 40) & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 48) & 255)) - 128.0,
        );
        scale[i] = 1.0 + @as(f64, @floatFromInt(h >> 56)) / 64.0;
        var pi: i32 = if (i % 16 == 0) -1 else @as(i32, @intCast(i - (i % 16) + (i % 4)));
        if (pi >= @as(i32, @intCast(i))) pi = -1;
        parent[i] = pi;
        world[i] = vm.matIdentity();
    }
    i = 0;
    while (i < NODES) : (i += 1) base_rot[i] = rot[i];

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
    _ = printf("transform %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

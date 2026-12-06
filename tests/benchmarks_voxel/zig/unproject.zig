// unproject.zig — Zig reference for the voxel unproject kernel.
// Mirrors c/unproject.c: look-at + perspective + cofactor inverse for 131072
// cameras, then four unprojected NDC points per camera.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const CAMERAS: usize = 131072;

var eye: [*]vm.Vec3 = undefined;
var target: [*]vm.Vec3 = undefined;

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
    var h: u64 = 0;
    var i: usize = 0;
    while (i < CAMERAS) : (i += 1) {
        const view = vm.matLookAt(eye[i], target[i], vm.v3(0.0, 1.0, 0.0));
        const proj = vm.matPerspective(16.0 / 9.0, 0.875);
        const vp = vm.matMul(proj, view);
        const inv = vm.matInverse(&vp) orelse vm.matIdentity();
        const m = &inv.m;
        var k: usize = 0;
        while (k < 4) : (k += 1) {
            const nx: f64 = if ((k & 1) != 0) 1.0 else -1.0;
            const ny: f64 = if ((k & 2) != 0) 1.0 else -1.0;
            const wx = m[0][0] * nx + m[1][0] * ny + m[2][0] * 0.5 + m[3][0];
            const wy = m[0][1] * nx + m[1][1] * ny + m[2][1] * 0.5 + m[3][1];
            const wz = m[0][2] * nx + m[1][2] * ny + m[2][2] * 0.5 + m[3][2];
            h = hashAdd(h, f64bits(wx));
            h = hashAdd(h, f64bits(wy));
            h = hashAdd(h, f64bits(wz));
        }
        h = hashAdd(h, f64bits(inv.m[0][0]));
        h = hashAdd(h, f64bits(inv.m[1][1]));
        h = hashAdd(h, f64bits(inv.m[2][2]));
        h = hashAdd(h, f64bits(inv.m[3][3]));
    }
    return h;
}

pub fn main() void {
    eye = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(CAMERAS * @sizeOf(vm.Vec3)))));
    target = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(CAMERAS * @sizeOf(vm.Vec3)))));
    var i: usize = 0;
    while (i < CAMERAS) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0xca3a3);
        eye[i] = vm.v3(
            @as(f64, @floatFromInt(h & 1023)) * 0.5 - 256.0,
            @as(f64, @floatFromInt((h >> 10) & 1023)) * 0.25 + 8.0,
            @as(f64, @floatFromInt((h >> 20) & 1023)) * 0.5 - 128.0,
        );
        target[i] = vm.v3(
            @as(f64, @floatFromInt((h >> 30) & 255)) - 128.0,
            @as(f64, @floatFromInt((h >> 38) & 255)) - 16.0,
            @as(f64, @floatFromInt((h >> 46) & 255)) - 128.0,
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
    _ = printf("unproject %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

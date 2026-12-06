// decompose.zig — Zig reference for the voxel decompose kernel.
// Mirrors c/decompose.c: scaled basis, reciprocal-transpose inverse and a
// fixed sample point round trip, 262144 bodies.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BODIES: usize = 262144;

var rot: [*]vm.Quat = undefined;
var scale: [*]vm.Vec3 = undefined;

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
    while (i < BODIES) : (i += 1) {
        const b = vm.basisFromQuat(rot[i]);
        const s = scale[i];
        const sb = vm.Basis{
            .x = vm.vscale(b.x, s.x),
            .y = vm.vscale(b.y, s.y),
            .z = vm.vscale(b.z, s.z),
        };
        const sx2 = s.x * s.x;
        const sy2 = s.y * s.y;
        const sz2 = s.z * s.z;
        const inv = vm.Basis{
            .x = vm.v3(sb.x.x / sx2, sb.y.x / sy2, sb.z.x / sz2),
            .y = vm.v3(sb.x.y / sx2, sb.y.y / sy2, sb.z.y / sz2),
            .z = vm.v3(sb.x.z / sx2, sb.y.z / sy2, sb.z.z / sz2),
        };
        const p = vm.v3(1.0, 2.0, 3.0);
        const q = vm.basisMulVec(sb, p);
        const rr = vm.basisMulVec(inv, q);
        h = hashAdd(h, f64bits(q.x));
        h = hashAdd(h, f64bits(q.y));
        h = hashAdd(h, f64bits(q.z));
        h = hashAdd(h, f64bits(rr.x));
        h = hashAdd(h, f64bits(rr.y));
        h = hashAdd(h, f64bits(rr.z));
        h = hashAdd(h, f64bits(sb.x.x));
        h = hashAdd(h, f64bits(sb.y.y));
        h = hashAdd(h, f64bits(sb.z.z));
    }
    return h;
}

pub fn main() void {
    rot = @as([*]vm.Quat, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Quat)))));
    scale = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BODIES * @sizeOf(vm.Vec3)))));
    var i: usize = 0;
    while (i < BODIES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0xdec0);
        rot[i] = vm.qnorm(vm.q4(
            @as(f64, @floatFromInt(h & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 8) & 255)) / 255.0 - 0.5,
            @as(f64, @floatFromInt((h >> 16) & 255)) / 255.0 - 0.5,
            0.5,
        ));
        scale[i] = vm.v3(
            0.5 + @as(f64, @floatFromInt((h >> 24) & 63)) * 0.25,
            0.5 + @as(f64, @floatFromInt((h >> 30) & 63)) * 0.25,
            0.5 + @as(f64, @floatFromInt((h >> 36) & 63)) * 0.25,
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
    _ = printf("decompose %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

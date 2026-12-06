// boxbox.zig — Zig reference for the voxel boxbox kernel.
// Mirrors c/boxbox.c: 8 frames of 15-axis SAT over 8192 oriented box pairs,
// warm-start impulses growing with depth and frame.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const PAIRS: usize = 8192;
const FRAMES: usize = 8;

var rot: [*]vm.Quat = undefined;
var pos: [*]vm.Vec3 = undefined;
var half: [*]vm.Vec3 = undefined;
var impulse: [*]vm.Vec3 = undefined;
var depth_out: [*]f64 = undefined;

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

fn satDepth(ra: vm.Quat, pa: vm.Vec3, rb: vm.Quat, pb: vm.Vec3, hf: vm.Vec3) f64 {
    const ba = vm.basisFromQuat(ra);
    const bb = vm.basisFromQuat(rb);
    var axes: [15]vm.Vec3 = undefined;
    axes[0] = vm.v3(ba.x.x, ba.x.y, ba.x.z);
    axes[1] = vm.v3(ba.y.x, ba.y.y, ba.y.z);
    axes[2] = vm.v3(ba.z.x, ba.z.y, ba.z.z);
    axes[3] = vm.v3(bb.x.x, bb.x.y, bb.x.z);
    axes[4] = vm.v3(bb.y.x, bb.y.y, bb.y.z);
    axes[5] = vm.v3(bb.z.x, bb.z.y, bb.z.z);
    var i: usize = 0;
    while (i < 3) : (i += 1) {
        var j: usize = 0;
        while (j < 3) : (j += 1) {
            axes[6 + i * 3 + j] = vm.vcross(axes[i], axes[3 + j]);
        }
    }
    var best: f64 = 1e30;
    var best_depth: f64 = -1e30;
    var a: usize = 0;
    while (a < 15) : (a += 1) {
        var n = axes[a];
        const len = vm.vlen(n);
        if (len < 1e-9) continue;
        n = vm.vscale(n, 1.0 / len);
        var ea = hf.x * (ba.x.x * n.x + ba.x.y * n.y + ba.x.z * n.z);
        if (ea < 0.0) ea = -ea;
        var eay = hf.y * (ba.y.x * n.x + ba.y.y * n.y + ba.y.z * n.z);
        if (eay < 0.0) eay = -eay;
        var eaz = hf.z * (ba.z.x * n.x + ba.z.y * n.y + ba.z.z * n.z);
        if (eaz < 0.0) eaz = -eaz;
        ea = ea + eay + eaz;
        var eb = hf.x * (bb.x.x * n.x + bb.x.y * n.y + bb.x.z * n.z);
        if (eb < 0.0) eb = -eb;
        var eby = hf.y * (bb.y.x * n.x + bb.y.y * n.y + bb.y.z * n.z);
        if (eby < 0.0) eby = -eby;
        var ebz = hf.z * (bb.z.x * n.x + bb.z.y * n.y + bb.z.z * n.z);
        if (ebz < 0.0) ebz = -ebz;
        eb = eb + eby + ebz;
        var dist = n.x * (pb.x - pa.x) + n.y * (pb.y - pa.y) + n.z * (pb.z - pa.z);
        if (dist < 0.0) dist = -dist;
        const overlap = ea + eb - dist;
        if (overlap < 0.0) return -1.0;
        if (overlap < best) {
            best = overlap;
            best_depth = overlap;
        }
    }
    return best_depth;
}

fn run() u64 {
    var i: usize = 0;
    while (i < PAIRS) : (i += 1) impulse[i] = vm.v3(0.0, 0.0, 0.0);
    var h: u64 = 0;
    var frame: usize = 0;
    while (frame < FRAMES) : (frame += 1) {
        i = 0;
        while (i < PAIRS) : (i += 1) {
            const depth = satDepth(rot[i * 2], pos[i * 2], rot[i * 2 + 1], pos[i * 2 + 1], half[i]);
            depth_out[i] = depth;
            if (depth < 0.0) continue;
            impulse[i] = vm.vadd(impulse[i], vm.vscale(
                vm.v3(0.1, 0.2, 0.3),
                depth * 0.25 + @as(f64, @floatFromInt(frame)) * 0.01,
            ));
            h = hashAdd(h, f64bits(depth));
            h = hashAdd(h, f64bits(impulse[i].x));
            h = hashAdd(h, f64bits(impulse[i].y));
            h = hashAdd(h, f64bits(impulse[i].z));
        }
    }
    return h;
}

pub fn main() void {
    rot = @as([*]vm.Quat, @ptrCast(@alignCast(x_alloc_bytes(PAIRS * 2 * @sizeOf(vm.Quat)))));
    pos = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(PAIRS * 2 * @sizeOf(vm.Vec3)))));
    half = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(PAIRS * @sizeOf(vm.Vec3)))));
    impulse = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(PAIRS * @sizeOf(vm.Vec3)))));
    depth_out = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(PAIRS * @sizeOf(f64)))));
    var i: usize = 0;
    while (i < PAIRS) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0xbb0);
        var k: usize = 0;
        while (k < 2) : (k += 1) {
            const sh = h >> @as(u6, @intCast(k * 8));
            rot[i * 2 + k] = vm.qnorm(vm.q4(
                @as(f64, @floatFromInt(sh & 255)) / 255.0 - 0.5,
                @as(f64, @floatFromInt((sh >> 8) & 255)) / 255.0 - 0.5,
                @as(f64, @floatFromInt((sh >> 16) & 255)) / 255.0 - 0.5,
                0.6,
            ));
            pos[i * 2 + k] = vm.v3(
                @as(f64, @floatFromInt(sh & 63)) * 0.5,
                @as(f64, @floatFromInt((sh >> 8) & 63)) * 0.5,
                @as(f64, @floatFromInt((sh >> 16) & 63)) * 0.5,
            );
        }
        half[i] = vm.v3(0.5, 0.75, 1.0);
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
    _ = printf("boxbox %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

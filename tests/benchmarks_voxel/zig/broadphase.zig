// broadphase.zig — Zig reference for the voxel broadphase kernel.
// Mirrors c/broadphase.c: 16 frames of 4096 tumbling boxes through a proxy
// hash grid with 27-cell queries.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const BOXES: usize = 4096;
const FRAMES: usize = 16;
const GRID: i32 = 32;
const CELL: f64 = 8.0;

var centre: [*]vm.Vec3 = undefined;
var half: [*]vm.Vec3 = undefined;
var rot: [*]vm.Quat = undefined;
var min_x: [*]f64 = undefined;
var min_y: [*]f64 = undefined;
var min_z: [*]f64 = undefined;
var max_x: [*]f64 = undefined;
var max_y: [*]f64 = undefined;
var max_z: [*]f64 = undefined;
var bucket: [*]i32 = undefined;
var next: [*]i32 = undefined;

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

fn cellIndex(cx: f64, cy: f64, cz: f64) i32 {
    var x: i32 = @intFromFloat(cx / CELL);
    var y: i32 = @intFromFloat(cy / CELL);
    var z: i32 = @intFromFloat(cz / CELL);
    if (x < 0) x = 0;
    if (y < 0) y = 0;
    if (z < 0) z = 0;
    if (x >= GRID) x = GRID - 1;
    if (y >= GRID) y = GRID - 1;
    if (z >= GRID) z = GRID - 1;
    return (z * GRID + y) * GRID + x;
}

fn run() u64 {
    var i: usize = 0;
    while (i < BOXES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x8a02);
        centre[i] = vm.v3(
            @as(f64, @floatFromInt(h & 255)) * 0.5,
            @as(f64, @floatFromInt((h >> 8) & 255)) * 0.5,
            @as(f64, @floatFromInt((h >> 16) & 255)) * 0.5,
        );
        rot[i] = vm.qnorm(vm.q4(
            @as(f64, @floatFromInt((h >> 24) & 63)) / 63.0 - 0.5,
            0.1,
            0.2,
            0.9,
        ));
    }
    var h: u64 = 0;
    var pairs: u64 = 0;
    var frame: usize = 0;
    while (frame < FRAMES) : (frame += 1) {
        i = 0;
        while (i < BOXES) : (i += 1) {
            rot[i] = vm.qnorm(vm.qmul(rot[i], vm.q4(0.001, 0.002, 0.0015, 0.9999)));
            centre[i] = vm.vadd(centre[i], vm.v3(0.05, -0.02, 0.03));
            const basis = vm.basisFromQuat(rot[i]);
            const ex = half[i].x * @abs(basis.x.x) + half[i].y * @abs(basis.x.y) + half[i].z * @abs(basis.x.z);
            const ey = half[i].x * @abs(basis.y.x) + half[i].y * @abs(basis.y.y) + half[i].z * @abs(basis.y.z);
            const ez = half[i].x * @abs(basis.z.x) + half[i].y * @abs(basis.z.y) + half[i].z * @abs(basis.z.z);
            min_x[i] = centre[i].x - ex;
            max_x[i] = centre[i].x + ex;
            min_y[i] = centre[i].y - ey;
            max_y[i] = centre[i].y + ey;
            min_z[i] = centre[i].z - ez;
            max_z[i] = centre[i].z + ez;
        }
        var g: usize = 0;
        while (g < @as(usize, @intCast(GRID * GRID * GRID))) : (g += 1) bucket[g] = -1;
        i = BOXES;
        while (i > 0) {
            i -= 1;
            const c = cellIndex(centre[i].x, centre[i].y, centre[i].z);
            next[i] = bucket[@intCast(c)];
            bucket[@intCast(c)] = @intCast(i);
        }
        i = 0;
        while (i < BOXES) : (i += 1) {
            const ci = cellIndex(centre[i].x, centre[i].y, centre[i].z);
            const gx = @mod(ci, GRID);
            const gy = @mod(@divTrunc(ci, GRID), GRID);
            const gz = @divTrunc(ci, GRID * GRID);
            var dz: i32 = -1;
            while (dz <= 1) : (dz += 1) {
                var dy: i32 = -1;
                while (dy <= 1) : (dy += 1) {
                    var dx: i32 = -1;
                    while (dx <= 1) : (dx += 1) {
                        const nx = gx + dx;
                        const ny = gy + dy;
                        const nz = gz + dz;
                        if (nx < 0 or ny < 0 or nz < 0 or nx >= GRID or ny >= GRID or nz >= GRID) continue;
                        const nc = (nz * GRID + ny) * GRID + nx;
                        var j = bucket[@intCast(nc)];
                        while (j >= 0) {
                            const ji: usize = @intCast(j);
                            if (j > i and
                                min_x[i] <= max_x[ji] and max_x[i] >= min_x[ji] and
                                min_y[i] <= max_y[ji] and max_y[i] >= min_y[ji] and
                                min_z[i] <= max_z[ji] and max_z[i] >= min_z[ji])
                            {
                                pairs += 1;
                                h = hashAdd(h, (@as(u64, @intCast(i)) << 32) | @as(u64, @intCast(j)));
                            }
                            j = next[ji];
                        }
                    }
                }
            }
        }
    }
    return hashAdd(h, pairs);
}

pub fn main() void {
    centre = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Vec3)))));
    half = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Vec3)))));
    rot = @as([*]vm.Quat, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(vm.Quat)))));
    min_x = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    min_y = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    min_z = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    max_x = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    max_y = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    max_z = @as([*]f64, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(f64)))));
    bucket = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(@as(usize, @intCast(GRID * GRID * GRID)) * @sizeOf(i32)))));
    next = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(BOXES * @sizeOf(i32)))));
    var i: usize = 0;
    while (i < BOXES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x8a02);
        centre[i] = vm.v3(
            @as(f64, @floatFromInt(h & 255)) * 0.5,
            @as(f64, @floatFromInt((h >> 8) & 255)) * 0.5,
            @as(f64, @floatFromInt((h >> 16) & 255)) * 0.5,
        );
        half[i] = vm.v3(0.5, 0.75, 1.0);
        rot[i] = vm.qnorm(vm.q4(
            @as(f64, @floatFromInt((h >> 24) & 63)) / 63.0 - 0.5,
            0.1,
            0.2,
            0.9,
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
    _ = printf("broadphase %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

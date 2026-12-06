// gas.zig — Zig reference for the voxel gas kernel.
// Mirrors c/gas.c: 4 substeps of the spatial-hash particle gas solver over
// 8192 particles and 4 stirring boxes.
const std = @import("std");
const vm = @import("vecmath.zig");

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const PARTICLES: usize = 8192;
const BOXES: usize = 4;
const SUBSTEPS: usize = 4;
const CELL: i32 = 2;
const GRID: i32 = 96;

var pos: [*]vm.Vec3 = undefined;
var vel: [*]vm.Vec3 = undefined;
var cell: [*]i32 = undefined;
var sorted: [*]i32 = undefined;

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

fn cellOf(p: vm.Vec3) i32 {
    var cx: i32 = @intFromFloat((p.x + 96.0) / @as(f64, CELL));
    var cy: i32 = @intFromFloat((p.y + 96.0) / @as(f64, CELL));
    var cz: i32 = @intFromFloat((p.z + 96.0) / @as(f64, CELL));
    if (cx < 0) cx = 0;
    if (cy < 0) cy = 0;
    if (cz < 0) cz = 0;
    if (cx >= GRID) cx = GRID - 1;
    if (cy >= GRID) cy = GRID - 1;
    if (cz >= GRID) cz = GRID - 1;
    return (cz * GRID + cy) * GRID + cx;
}

fn restore() void {
    var i: usize = 0;
    while (i < PARTICLES) : (i += 1) {
        const h = mix64(@as(u64, i) ^ 0x6a5);
        pos[i] = vm.v3(
            @as(f64, @floatFromInt(h & 1023)) * 0.1875 - 96.0,
            @as(f64, @floatFromInt((h >> 10) & 1023)) * 0.1875 - 96.0,
            @as(f64, @floatFromInt((h >> 20) & 1023)) * 0.1875 - 96.0,
        );
        vel[i] = vm.v3(
            @as(f64, @floatFromInt((h >> 30) & 31)) * 0.01 - 0.15,
            @as(f64, @floatFromInt((h >> 35) & 31)) * 0.01 - 0.15,
            @as(f64, @floatFromInt((h >> 40) & 31)) * 0.01 - 0.15,
        );
    }
}

fn run() u64 {
    restore();
    var bx: [BOXES]f64 = undefined;
    var by: [BOXES]f64 = undefined;
    var bz: [BOXES]f64 = undefined;
    var b: usize = 0;
    while (b < BOXES) : (b += 1) {
        bx[b] = 0.0;
        by[b] = @as(f64, @floatFromInt(b)) * 8.0 - 12.0;
        bz[b] = 0.0;
    }
    var h: u64 = 0;
    var sub: usize = 0;
    while (sub < SUBSTEPS) : (sub += 1) {
        var i: usize = 0;
        while (i < PARTICLES) : (i += 1) {
            cell[i] = cellOf(pos[i]);
            sorted[i] = @intCast(i);
        }
        i = 1;
        while (i < PARTICLES) : (i += 1) {
            const keyi = sorted[i];
            const key = cell[@intCast(keyi)];
            var j: i64 = @as(i64, @intCast(i)) - 1;
            while (j >= 0 and cell[@intCast(sorted[@intCast(j)])] > key) : (j -= 1) {
                sorted[@intCast(j + 1)] = sorted[@intCast(j)];
            }
            sorted[@intCast(j + 1)] = keyi;
        }
        var s: usize = 0;
        while (s < PARTICLES) : (s += 1) {
            const pi: usize = @intCast(sorted[s]);
            const ci = cell[pi];
            const cx = @mod(ci, GRID);
            const cy = @mod(@divTrunc(ci, GRID), GRID);
            const cz = @divTrunc(ci, GRID * GRID);
            var px: f64 = 0.0;
            var py: f64 = 0.0;
            var pz: f64 = 0.0;
            var dz: i32 = -1;
            while (dz <= 1) : (dz += 1) {
                var dy: i32 = -1;
                while (dy <= 1) : (dy += 1) {
                    var dx: i32 = -1;
                    while (dx <= 1) : (dx += 1) {
                        const nx = cx + dx;
                        const ny = cy + dy;
                        const nz = cz + dz;
                        if (nx < 0 or ny < 0 or nz < 0 or nx >= GRID or ny >= GRID or nz >= GRID) continue;
                        const nc = (nz * GRID + ny) * GRID + nx;
                        var q: usize = 0;
                        while (q < PARTICLES) : (q += 1) {
                            const j2: usize = @intCast(sorted[q]);
                            if (cell[j2] != nc or j2 == pi) continue;
                            const d = vm.vsub(pos[j2], pos[pi]);
                            const len2 = vm.vdot(d, d);
                            if (len2 > 1e-9 and len2 < 4.0) {
                                const f = 0.05 / (len2 + 0.5);
                                px -= d.x * f;
                                py -= d.y * f;
                                pz -= d.z * f;
                            }
                        }
                    }
                }
            }
            vel[pi] = vm.vadd(vel[pi], vm.v3(px, py, pz));
        }
        b = 0;
        while (b < BOXES) : (b += 1) {
            var pi2: usize = 0;
            while (pi2 < PARTICLES) : (pi2 += 1) {
                const d = vm.vsub(pos[pi2], vm.v3(bx[b], by[b], bz[b]));
                if (@abs(d.x) < 2.0 and @abs(d.y) < 2.0 and @abs(d.z) < 2.0) {
                    vel[pi2] = vm.vadd(vel[pi2], vm.v3(d.x * 0.05, d.y * 0.05, d.z * 0.05));
                }
            }
        }
        i = 0;
        while (i < PARTICLES) : (i += 1) pos[i] = vm.vadd(pos[i], vm.vscale(vel[i], 0.05));
        var psum: f64 = 0.0;
        i = 0;
        while (i < PARTICLES) : (i += 1) {
            const one = pos[i].x + pos[i].y + pos[i].z;
            psum += one;
        }
        h = hashAdd(h, f64bits(psum));
        h = hashAdd(h, f64bits(vel[sub * 2048].x));
    }
    return h;
}

pub fn main() void {
    pos = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(PARTICLES * @sizeOf(vm.Vec3)))));
    vel = @as([*]vm.Vec3, @ptrCast(@alignCast(x_alloc_bytes(PARTICLES * @sizeOf(vm.Vec3)))));
    cell = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(PARTICLES * @sizeOf(i32)))));
    sorted = @as([*]i32, @ptrCast(@alignCast(x_alloc_bytes(PARTICLES * @sizeOf(i32)))));
    restore();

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
    _ = printf("gas %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

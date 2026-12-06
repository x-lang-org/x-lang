// mass.zig — Zig reference for the voxel mass kernel.
//
// Mirrors c/mass.c: 128 bodies of 32^3 occupancy, unit-mass voxels at cell
// centres, folding mass, centre of mass and the inertia diagonal by f64 bits.
const std = @import("std");

const BODIES: usize = 128;
const DIM: usize = 32;
const VOXELS: usize = DIM * DIM * DIM;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var occ: [*]u8 = undefined;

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

fn run() u64 {
    var h: u64 = 0;
    var b: usize = 0;
    while (b < BODIES) : (b += 1) {
        const mbase = occ + b * VOXELS;
        var mass: f64 = 0.0;
        var cx: f64 = 0.0;
        var cy: f64 = 0.0;
        var cz: f64 = 0.0;
        var ixx: f64 = 0.0;
        var iyy: f64 = 0.0;
        var izz: f64 = 0.0;
        var z: usize = 0;
        while (z < DIM) : (z += 1) {
            var y: usize = 0;
            while (y < DIM) : (y += 1) {
                var x: usize = 0;
                while (x < DIM) : (x += 1) {
                    if (mbase[(z * DIM + y) * DIM + x] == 0) continue;
                    const px = @as(f64, @floatFromInt(x)) + 0.5;
                    const py = @as(f64, @floatFromInt(y)) + 0.5;
                    const pz = @as(f64, @floatFromInt(z)) + 0.5;
                    mass += 1.0;
                    cx += px;
                    cy += py;
                    cz += pz;
                    ixx += py * py + pz * pz;
                    iyy += px * px + pz * pz;
                    izz += px * px + py * py;
                }
            }
        }
        var comx: f64 = 0.0;
        var comy: f64 = 0.0;
        var comz: f64 = 0.0;
        if (mass > 0.0) {
            comx = cx / mass;
            comy = cy / mass;
            comz = cz / mass;
        }
        h = hashAdd(h, @intFromFloat(mass));
        h = hashAdd(h, @as(u64, @bitCast(comx)));
        h = hashAdd(h, @as(u64, @bitCast(comy)));
        h = hashAdd(h, @as(u64, @bitCast(comz)));
        h = hashAdd(h, @as(u64, @bitCast(ixx)));
        h = hashAdd(h, @as(u64, @bitCast(iyy)));
        h = hashAdd(h, @as(u64, @bitCast(izz)));
    }
    return h;
}

pub fn main() void {
    occ = @as([*]u8, @ptrCast(@alignCast(x_alloc_bytes(BODIES * VOXELS))));
    var i: usize = 0;
    while (i < BODIES * VOXELS) : (i += 1) {
        occ[i] = if ((mix64(@as(u64, i) ^ 0x51f) & 7) < 3) 1 else 0;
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
    _ = printf("mass %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

// dda.zig — Zig reference for the voxel dda kernel.
//
// Mirrors c/dda.c: same occupancy seed, DDA next-cell rule and checksum
// folding. Allocation and the monotonic clock come from the shared C runtime
// (xrt.c, linked with -lc) so the reference does not depend on Zig std APIs
// that move between releases. Scale anchors are top-level `const`s the
// harness rewrites textually.
const std = @import("std");

const N: usize = 128;
const RAYS: usize = 100000;
const CELLS: usize = N * N * N;

extern "c" fn sqrt(x: f64) f64;
extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var words: [*]u64 = undefined;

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

const Rng = struct {
    s: u64,
    fn next(self: *Rng) u64 {
        self.s +%= 0x9e3779b97f4a7c15;
        return mix64(self.s);
    }
    fn unit(self: *Rng) f32 {
        return @as(f32, @floatFromInt(self.next() >> 40)) * (1.0 / 16777216.0);
    }
};

fn solid(x: i64, y: i64, z: i64) bool {
    const i: usize = (@as(usize, @intCast(x)) * N + @as(usize, @intCast(y))) * N + @as(usize, @intCast(z));
    return ((words[i >> 6] >> @as(u6, @intCast(i & 63))) & 1) == 1;
}

fn run() u64 {
    var rng: Rng = .{ .s = 0x1234 };
    var h: u64 = 0;
    var r: usize = 0;
    while (r < RAYS) : (r += 1) {
        const ox = rng.unit() * @as(f32, @floatFromInt(N));
        const oy = rng.unit() * @as(f32, @floatFromInt(N));
        const oz = rng.unit() * @as(f32, @floatFromInt(N));
        var dx = rng.unit() * 2.0 - 1.0;
        var dy = rng.unit() * 2.0 - 1.0;
        var dz = rng.unit() * 2.0 - 1.0;
        var len = @as(f32, @floatCast(sqrt(@as(f64, dx * dx + dy * dy + dz * dz))));
        if (len < 1e-3) {
            dx = 1.0;
            dy = 0.0;
            dz = 0.0;
            len = 1.0;
        }
        dx /= len;
        dy /= len;
        dz /= len;
        if (@abs(dx) < 1e-6) dx = 1e-6;
        if (@abs(dy) < 1e-6) dy = 1e-6;
        if (@abs(dz) < 1e-6) dz = 1e-6;

        var ix: i64 = @intFromFloat(ox);
        var iy: i64 = @intFromFloat(oy);
        var iz: i64 = @intFromFloat(oz);
        const sx: i64 = if (dx > 0) 1 else -1;
        const sy: i64 = if (dy > 0) 1 else -1;
        const sz: i64 = if (dz > 0) 1 else -1;
        const invx = 1.0 / dx;
        const invy = 1.0 / dy;
        const invz = 1.0 / dz;
        const tdx = @abs(invx);
        const tdy = @abs(invy);
        const tdz = @abs(invz);
        var tx = (@as(f32, @floatFromInt(ix)) - ox) * invx;
        var ty = (@as(f32, @floatFromInt(iy)) - oy) * invy;
        var tz = (@as(f32, @floatFromInt(iz)) - oz) * invz;
        if (dx > 0) tx = (@as(f32, @floatFromInt(ix + 1)) - ox) * invx;
        if (dy > 0) ty = (@as(f32, @floatFromInt(iy + 1)) - oy) * invy;
        if (dz > 0) tz = (@as(f32, @floatFromInt(iz + 1)) - oz) * invz;

        var steps: u32 = 0;
        while (true) {
            if (solid(ix, iy, iz)) {
                const cell: u64 = (@as(u64, @intCast(ix)) * N + @as(u64, @intCast(iy))) * N + @as(u64, @intCast(iz));
                h = hashAdd(h, cell | (@as(u64, steps) << 32));
                break;
            }
            if (tx < ty) {
                if (tx < tz) {
                    ix += sx;
                    tx += tdx;
                } else {
                    iz += sz;
                    tz += tdz;
                }
            } else {
                if (ty < tz) {
                    iy += sy;
                    ty += tdy;
                } else {
                    iz += sz;
                    tz += tdz;
                }
            }
            steps += 1;
            if (ix < 0 or iy < 0 or iz < 0 or ix >= N or iy >= N or iz >= N) {
                h = hashAdd(h, 0xffffffff ^ @as(u64, steps));
                break;
            }
        }
    }
    return h;
}

pub fn main() void {
    const raw = x_alloc_bytes(CELLS / 64 * @sizeOf(u64));
    words = @as([*]u64, @ptrCast(@alignCast(raw)));
    var i: usize = 0;
    while (i < CELLS / 64) : (i += 1) words[i] = 0;
    i = 0;
    while (i < CELLS) : (i += 1) {
        if ((mix64(i) & 7) == 0) {
            words[i >> 6] |= @as(u64, 1) << @as(u6, @intCast(i & 63));
        }
    }

    // Fixed repetition count, matching the other lanes' harness default.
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
    _ = printf("dda %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

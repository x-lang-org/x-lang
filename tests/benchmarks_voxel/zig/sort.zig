// sort.zig — Zig reference for the voxel sort kernel.
//
// Same introsort, comparison order and sampling stride as c/sort.c. Keys are
// shifted down to the signed-positive range so every language orders them
// identically.
const std = @import("std");

const KEYS: usize = 1 << 19;
const SAMPLE_STRIDE: usize = 977;

extern "c" fn x_alloc_bytes(n: usize) *anyopaque;
extern "c" fn x_now_ns() i64;
extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

var keys: [*]u64 = undefined;
var initial: [*]u64 = undefined;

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

fn rngNext(s: *u64) u64 {
    s.* +%= 0x9e3779b97f4a7c15;
    return mix64(s.*);
}

fn siftDown(a: [*]u64, root0: usize, n: usize) void {
    var root = root0;
    while (true) {
        const child = root * 2 + 1;
        if (child >= n) break;
        var c = child;
        if (child + 1 < n and a[child] < a[child + 1]) c = child + 1;
        if (a[root] >= a[c]) break;
        const t = a[root];
        a[root] = a[c];
        a[c] = t;
        root = c;
    }
}

fn heapsortRange(a: [*]u64, n: usize) void {
    var i = n / 2;
    while (i > 0) {
        i -= 1;
        siftDown(a, i, n);
    }
    var e = n;
    while (e > 1) {
        e -= 1;
        const t = a[0];
        a[0] = a[e];
        a[e] = t;
        siftDown(a, 0, e);
    }
}

fn introsort(a: [*]u64, n0: usize, depth0: usize) void {
    var n = n0;
    var depth = depth0;
    var base: [*]u64 = a;
    while (n > 16) {
        if (depth == 0) {
            heapsortRange(base, n);
            return;
        }
        depth -= 1;
        const mid = n / 2;
        if (base[mid] < base[0]) {
            const t = base[mid];
            base[mid] = base[0];
            base[0] = t;
        }
        if (base[n - 1] < base[0]) {
            const t = base[n - 1];
            base[n - 1] = base[0];
            base[0] = t;
        }
        if (base[n - 1] < base[mid]) {
            const t = base[n - 1];
            base[n - 1] = base[mid];
            base[mid] = t;
        }
        const pivot = base[mid];
        base[mid] = base[n - 1];
        var i: usize = 0;
        var j: isize = @as(isize, @intCast(n - 2));
        while (i <= @as(usize, @intCast(j))) {
            while (base[i] < pivot) i += 1;
            while (j >= 0 and base[@as(usize, @intCast(j))] > pivot) j -= 1;
            if (i <= @as(usize, @intCast(j))) {
                const t = base[i];
                base[i] = base[@as(usize, @intCast(j))];
                base[@as(usize, @intCast(j))] = t;
                i += 1;
                j -= 1;
            }
        }
        base[n - 1] = base[i];
        base[i] = pivot;
        const left_n = i;
        const right_n = n - i - 1;
        if (left_n < right_n) {
            introsort(base, left_n, depth);
            base = base + (i + 1);
            n = right_n;
        } else {
            introsort(base + (i + 1), right_n, depth);
            n = i;
        }
    }
    // Insertion sort over [base, base+n): mirrors the C loop with a signed
    // index so `j >= 0` terminates exactly like the reference.
    var k: usize = 1;
    while (k < n) : (k += 1) {
        const key = base[k];
        var j: isize = @as(isize, @intCast(k)) - 1;
        while (j >= 0 and base[@as(usize, @intCast(j))] > key) {
            base[@as(usize, @intCast(j)) + 1] = base[@as(usize, @intCast(j))];
            j -= 1;
        }
        base[@as(usize, @intCast(j + 1))] = key;
    }
}

fn depthLimit(n0: usize) usize {
    var n = n0;
    var d: usize = 0;
    while (n > 1) {
        n >>= 1;
        d += 1;
    }
    return d * 2;
}

fn run() u64 {
    @memcpy(keys[0..KEYS], initial[0..KEYS]);
    introsort(keys, KEYS, depthLimit(KEYS));
    var h: u64 = 0;
    var i: usize = 0;
    while (i < KEYS) : (i += SAMPLE_STRIDE) {
        h = hashAdd(h, keys[i]);
    }
    return hashAdd(h, keys[KEYS - 1]);
}

pub fn main() void {
    keys = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(KEYS * @sizeOf(u64)))));
    initial = @as([*]u64, @ptrCast(@alignCast(x_alloc_bytes(KEYS * @sizeOf(u64)))));
    var s: u64 = 0x5027;
    var i: usize = 0;
    while (i < KEYS) : (i += 1) initial[i] = rngNext(&s) >> 1;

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
    _ = printf("sort %lld %lld %016llx\n", @as(c_longlong, best), @as(c_longlong, @divTrunc(total, @as(i64, @intCast(reps)))), @as(c_ulonglong, checksum));
}

//! Fannkuch-redux benchmark — Zig reference implementation.
//!
//! Same permutation walk, checksum parity and output as fannkuch-redux.c.
//! Scale is a top-level `const` rewritten by the harness.
const N: usize = 7;

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;

const std = @import("std");

pub fn main() void {
    const n = N;
    const perm = std.heap.page_allocator.alloc(i32, n) catch unreachable;
    const perm1 = std.heap.page_allocator.alloc(i32, n) catch unreachable;
    const count = std.heap.page_allocator.alloc(i32, n) catch unreachable;

    for (perm1, 0..) |*p, i| p.* = @intCast(i);

    var r: usize = n;
    var max_flips: i32 = 0;
    var checksum: i64 = 0;
    var perm_count: i32 = 0;
    var running = true;

    while (running) {
        while (r != 1) {
            count[r - 1] = @intCast(r);
            r -= 1;
        }

        for (perm, perm1) |*p, p1| p.* = p1;

        var flips: i32 = 0;
        var k0: i32 = perm[0];
        if (k0 != 0) {
            flips = 0;
            while (true) {
                var lo: usize = 1;
                var hi: usize = @intCast(k0 - 1);
                while (lo < hi) : ({
                    lo += 1;
                    hi -= 1;
                }) {
                    const t = perm[lo];
                    perm[lo] = perm[hi];
                    perm[hi] = t;
                }
                const t = perm[0];
                perm[0] = perm[@intCast(k0)];
                perm[@intCast(k0)] = t;
                flips += 1;
                k0 = perm[0];
                if (k0 == 0) break;
            }
            if (flips > max_flips) max_flips = flips;
        }

        if (@mod(perm_count, 2) == 0) {
            checksum += flips;
        } else {
            checksum -= flips;
        }

        var next_perm = true;
        while (next_perm) {
            if (r == n) {
                _ = printf("%lld\n", @as(c_longlong, checksum));
                running = false;
                next_perm = false;
            } else {
                const first = perm1[0];
                var j: usize = 0;
                while (j < r) : (j += 1) perm1[j] = perm1[j + 1];
                perm1[r] = first;

                count[r] -= 1;
                if (count[r] > 0) {
                    next_perm = false;
                } else {
                    r += 1;
                }
            }
        }
        perm_count += 1;
    }

    _ = printf("Pfannkuchen(%d) = %d\n", @as(c_int, @intCast(n)), @as(c_int, max_flips));
}

//! Pidigits benchmark — Zig reference implementation.
//!
//! Uses the same Rabinowitz–Wagon spigot as pidigits.c so the digit sequence
//! is identical, then prints 10-digit chunks with the same padding.
const N_DIGITS: usize = 27;

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn putchar(c: i32) c_int;

const std = @import("std");

fn compute_pi_digits(n: usize, out: []u8) void {
    const want = n + 1;
    const len = (10 * want) / 3 + 2;
    const alloc = std.heap.page_allocator;
    const a = alloc.alloc(i32, len) catch unreachable;
    for (a) |*p| p.* = 2;

    var buf: []u8 = out[0 .. n + 2];
    var produced: usize = 0;
    var nines: usize = 0;
    var predigit: u8 = 0;

    while (produced < want) {
        var q: i64 = 0;
        var i: i64 = @intCast(len);
        i -= 1;
        while (i >= 0) : (i -= 1) {
            const idx: usize = @intCast(i);
            const x: i64 = 10 * @as(i64, a[idx]) + q * (i + 1);
            a[idx] = @intCast(@mod(x, 2 * i + 1));
            q = @divTrunc(x, 2 * i + 1);
        }
        a[0] = @intCast(@mod(q, 10));
        q = @divTrunc(q, 10);
        if (q == 9) {
            nines += 1;
        } else if (q == 10) {
            buf[produced] = '0' + predigit + 1;
            produced += 1;
            var k: usize = 0;
            while (k < nines and produced < want) : (k += 1) {
                buf[produced] = '0';
                produced += 1;
            }
            predigit = 0;
            nines = 0;
        } else {
            buf[produced] = '0' + predigit;
            produced += 1;
            predigit = @intCast(q);
            var k: usize = 0;
            while (k < nines and produced < want) : (k += 1) {
                buf[produced] = '9';
                produced += 1;
            }
            nines = 0;
        }
    }
}

pub fn main() void {
    const n = N_DIGITS;
    const alloc = std.heap.page_allocator;
    const raw = alloc.alloc(u8, n + 2) catch unreachable;
    compute_pi_digits(n, raw);
    // Mirror C: the spigot's first byte is the discarded leading digit.
    const digits = raw[1 .. 1 + n];

    var i: usize = 0;
    while (i < n) : (i += 10) {
        const chunk = if (i + 10 <= n) @as(usize, 10) else n - i;
        var c: usize = 0;
        while (c < chunk) : (c += 1) _ = putchar(@intCast(digits[i + c]));
        var pad = chunk;
        while (pad < 10) : (pad += 1) _ = putchar(' ');
        _ = printf("\t:%d\n", @as(c_int, @intCast(i + chunk)));
    }
}

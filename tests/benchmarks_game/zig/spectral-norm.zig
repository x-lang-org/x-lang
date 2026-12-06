//! Spectral-norm benchmark — Zig reference implementation.
//!
//! Same matrix definition, iteration count and 9-digit formatting as
//! spectral-norm.c. The formatter mirrors C's add-then-truncate rounding rather
//! than std.fmt, so output is byte-identical.
const N: usize = 100;

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn floor(x: f64) f64;

const std = @import("std");

fn eval_A(i: usize, j: usize) f64 {
    const ij: i64 = @as(i64, @intCast(i)) + @as(i64, @intCast(j));
    return 1.0 / @as(f64, @floatFromInt(@divTrunc(ij * (ij + 1), 2) + @as(i64, @intCast(i)) + 1));
}

fn eval_A_times_u(n: usize, u: []const f64, au: []f64) void {
    var i: usize = 0;
    while (i < n) : (i += 1) {
        var sum: f64 = 0.0;
        var j: usize = 0;
        while (j < n) : (j += 1) {
            sum = sum + eval_A(i, j) * u[j];
        }
        au[i] = sum;
    }
}

fn eval_At_times_u(n: usize, u: []const f64, atu: []f64) void {
    var i: usize = 0;
    while (i < n) : (i += 1) {
        var sum: f64 = 0.0;
        var j: usize = 0;
        while (j < n) : (j += 1) {
            sum = sum + eval_A(j, i) * u[j];
        }
        atu[i] = sum;
    }
}

fn eval_AtA_times_u(n: usize, u: []const f64, atu: []f64, temp: []f64) void {
    eval_A_times_u(n, u, temp);
    eval_At_times_u(n, temp, atu);
}

fn format_float_9(comptime cap: usize, x: f64) [cap:0]u8 {
    var out: [cap:0]u8 = undefined;
    out[0] = 0;
    var v = x;
    var pos: usize = 0;
    if (v < 0.0) {
        out[pos] = '-';
        pos += 1;
        v = -v;
    }
    v = v + 0.0000000005;
    const ip: i64 = @intFromFloat(floor(v));
    // integer part
    var tmp: [24]u8 = undefined;
    var n: usize = 0;
    var iv = ip;
    if (iv == 0) {
        tmp[0] = '0';
        n = 1;
    } else {
        while (iv > 0) : (iv = @divTrunc(iv, 10)) {
            tmp[n] = @intCast('0' + @as(u8, @intCast(@mod(iv, 10))));
            n += 1;
        }
        var k: usize = n;
        while (k > 0) : (k -= 1) {
            out[pos] = tmp[k - 1];
            pos += 1;
        }
    }
    out[pos] = '.';
    pos += 1;
    var fp = v - @as(f64, @floatFromInt(ip));
    var i: usize = 0;
    while (i < 9) : (i += 1) {
        fp = fp * 10.0;
        const digit: i64 = @intFromFloat(floor(fp));
        out[pos] = @intCast('0' + @as(u8, @intCast(digit)));
        pos += 1;
        fp = fp - @as(f64, @floatFromInt(digit));
    }
    out[pos] = 0;
    return out;
}

pub fn main() void {
    const n = N;
    const alloc = std.heap.page_allocator;
    const u = alloc.alloc(f64, n) catch unreachable;
    const v = alloc.alloc(f64, n) catch unreachable;
    const temp = alloc.alloc(f64, n) catch unreachable;
    for (u) |*p| p.* = 1.0;
    for (v) |*p| p.* = 0.0;
    for (temp) |*p| p.* = 0.0;

    var i: usize = 0;
    while (i < 10) : (i += 1) {
        eval_AtA_times_u(n, u, v, temp);
        eval_AtA_times_u(n, v, u, temp);
    }

    var vbv: f64 = 0.0;
    var vv: f64 = 0.0;
    var j: usize = 0;
    while (j < n) : (j += 1) {
        vbv = vbv + u[j] * v[j];
        vv = vv + v[j] * v[j];
    }

    const buf = format_float_9(80, @sqrt(vbv / vv));
    _ = printf("%s\n", @as([*:0]const u8, @ptrCast(&buf)));
}

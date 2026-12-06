//! Mandelbrot ASCII generator — Zig reference implementation.
//!
//! Same iteration count, coordinate mapping and output as mandelbrot.c and
//! mandelbrot.toml. Scale is a top-level `const` so the harness can rewrite it
//! textually, exactly as it rewrites the C `-D` macros and the X source.
const SIZE: usize = 40;

const std = @import("std");

extern "c" fn putchar(c: i32) i32;
extern "c" fn fflush(stream: ?*anyopaque) i32;

pub fn main() void {
    const size = SIZE;
    const max_iter: usize = 50;
    const div: f64 = @floatFromInt(size - 1);

    var y: usize = 0;
    while (y < size) : (y += 1) {
        const ci = -1.25 + @as(f64, @floatFromInt(y)) * 2.5 / div;
        var x: usize = 0;
        while (x < size) : (x += 1) {
            const cr = -2.0 + @as(f64, @floatFromInt(x)) * 2.5 / div;

            var zr: f64 = 0.0;
            var zi: f64 = 0.0;
            var is_in = true;
            var iter: usize = 0;
            while (iter < max_iter) {
                const zr_new = zr * zr - zi * zi + cr;
                const zi_new = 2.0 * zr * zi + ci;
                zr = zr_new;
                zi = zi_new;
                if (zr * zr + zi * zi > 4.0) {
                    is_in = false;
                    iter = max_iter;
                } else {
                    iter += 1;
                }
            }
            _ = putchar(if (is_in) '*' else ' ');
        }
        _ = putchar('\n');
    }
}

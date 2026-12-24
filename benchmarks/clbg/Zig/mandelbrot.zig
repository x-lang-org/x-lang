// CLBG benchmark: mandelbrot (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

fn parseArg(init: std.process.Init, default: usize) usize {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return default;
    if (args.len > 1) return std.fmt.parseInt(usize, args[1], 10) catch default;
    return default;
}

pub fn main(init: std.process.Init) !void {
    const w = parseArg(init, 2000);
    const h = w;
    const max_iter = 50;
    const limit2: f64 = 4.0;

    var out_buf: [65536]u8 = undefined;
    var writer = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &writer.interface;
    try out.print("P4\n{d} {d}\n", .{ w, h });

    var bit_num: usize = 0;
    var byte_acc: u8 = 0;
    for (0..h) |y| {
        const ci = 2.0 * @as(f64, @floatFromInt(y)) / @as(f64, @floatFromInt(h)) - 1.0;
        for (0..w) |x| {
            const cr = 2.0 * @as(f64, @floatFromInt(x)) / @as(f64, @floatFromInt(w)) - 1.5;
            var zr: f64 = 0.0;
            var zi: f64 = 0.0;
            var tr: f64 = 0.0;
            var ti: f64 = 0.0;
            var i: usize = 0;
            while (i < max_iter and tr + ti <= limit2) : (i += 1) {
                zi = 2.0 * zr * zi + ci;
                zr = tr - ti + cr;
                tr = zr * zr;
                ti = zi * zi;
            }
            byte_acc = byte_acc << 1;
            if (tr + ti <= limit2) {
                byte_acc |= 1;
            }
            bit_num += 1;
            if (bit_num == 8) {
                try out.writeByte(byte_acc);
                byte_acc = 0;
                bit_num = 0;
            } else if (x == w - 1) {
                const shift: u3 = @intCast(8 - @mod(w, 8));
                byte_acc = byte_acc << shift;
                try out.writeByte(byte_acc);
                byte_acc = 0;
                bit_num = 0;
            }
        }
    }
    try out.flush();
}

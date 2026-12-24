// CLBG benchmark: pidigits (Zig, single-threaded, Zig standard library bigint)
//
// Implements Gibbons' unbounded spigot algorithm (extract(3) / extract(4))
// using the general arbitrary-precision integers from std.math.big.int.

const std = @import("std");

fn extractDigit(
    multiplier: *const std.math.big.int.Managed,
    num: *const std.math.big.int.Managed,
    acc: *const std.math.big.int.Managed,
    den: *const std.math.big.int.Managed,
    tmp1: *std.math.big.int.Managed,
    tmp2: *std.math.big.int.Managed,
    quotient: *std.math.big.int.Managed,
    remainder: *std.math.big.int.Managed,
) !i64 {
    try tmp1.mul(num, multiplier);
    try tmp2.add(acc, tmp1);
    try quotient.divTrunc(remainder, tmp2, den);
    return try quotient.toInt(i64);
}

fn parseArg(init: std.process.Init, default: usize) usize {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return default;
    if (args.len > 1) return std.fmt.parseInt(usize, args[1], 10) catch default;
    return default;
}

pub fn main(init: std.process.Init) !void {
    const n = parseArg(init, 30);
    const alloc = init.gpa;

    const Big = std.math.big.int.Managed;
    var acc = try Big.init(alloc);
    defer acc.deinit();
    var den = try Big.init(alloc);
    defer den.deinit();
    var num = try Big.init(alloc);
    defer num.deinit();
    var tmp1 = try Big.init(alloc);
    defer tmp1.deinit();
    var tmp2 = try Big.init(alloc);
    defer tmp2.deinit();
    var quotient = try Big.init(alloc);
    defer quotient.deinit();
    var remainder = try Big.init(alloc);
    defer remainder.deinit();
    var two = try Big.init(alloc);
    defer two.deinit();
    var three = try Big.init(alloc);
    defer three.deinit();
    var four = try Big.init(alloc);
    defer four.deinit();
    var ten = try Big.init(alloc);
    defer ten.deinit();
    var k_big = try Big.init(alloc);
    defer k_big.deinit();
    var k2_big = try Big.init(alloc);
    defer k2_big.deinit();
    var digit_big = try Big.init(alloc);
    defer digit_big.deinit();

    try acc.set(0);
    try den.set(1);
    try num.set(1);
    try two.set(2);
    try three.set(3);
    try four.set(4);
    try ten.set(10);

    var out_buf: [1 << 16]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;

    var i: usize = 0;
    var k: i64 = 0;
    while (i < n) {
        k += 1;
        const k2 = 2 * k + 1;
        try k_big.set(k);
        try k2_big.set(k2);

        try tmp1.mul(&num, &two);
        try tmp2.add(&acc, &tmp1);
        try acc.mul(&tmp2, &k2_big);
        try den.mul(&den, &k2_big);
        try num.mul(&num, &k_big);

        if (num.order(acc) != .gt) {
            const d3 = try extractDigit(&three, &num, &acc, &den, &tmp1, &tmp2, &quotient, &remainder);
            const d4 = try extractDigit(&four, &num, &acc, &den, &tmp1, &tmp2, &quotient, &remainder);
            if (d3 == d4) {
                try out.writeByte(@intCast('0' + d3));
                i += 1;
                if (i % 10 == 0 or i == n) {
                    try out.print("\t:{d}\n", .{i});
                }
                try digit_big.set(d3);
                try tmp1.mul(&den, &digit_big);
                try acc.sub(&acc, &tmp1);
                try acc.mul(&acc, &ten);
                try num.mul(&num, &ten);
            }
        }
    }
    try out.flush();
}

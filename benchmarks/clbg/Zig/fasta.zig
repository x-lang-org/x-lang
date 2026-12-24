// CLBG benchmark: fasta (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

const IM: i64 = 139968;
const IA: i64 = 3877;
const IC: i64 = 29573;
const LINE_LENGTH: usize = 60;

const Rng = struct {
    last: i64 = 42,

    fn genRandom(self: *Rng, max: f64) f64 {
        self.last = @mod(self.last * IA + IC, IM);
        return max * @as(f64, @floatFromInt(self.last)) / @as(f64, @floatFromInt(IM));
    }
};

const AminoAcid = struct {
    c: u8,
    p: f64,
};

fn makeCumulative(genelist: []AminoAcid) void {
    var cp: f64 = 0.0;
    for (genelist) |*a| {
        cp += a.p;
        a.p = cp;
    }
}

fn selectRandom(genelist: []const AminoAcid, rng: *Rng) u8 {
    const r = rng.genRandom(1.0);
    if (r < genelist[0].p) return genelist[0].c;
    var lo: usize = 0;
    var hi: usize = genelist.len - 1;
    while (hi > lo + 1) {
        const i = (hi + lo) / 2;
        if (r < genelist[i].p) {
            hi = i;
        } else {
            lo = i;
        }
    }
    return genelist[hi].c;
}

fn makeRandomFasta(
    id: []const u8,
    desc: []const u8,
    genelist: []const AminoAcid,
    n: usize,
    rng: *Rng,
    out: *std.Io.Writer,
) !void {
    try out.print(">{s} {s}\n", .{ id, desc });
    var line: [LINE_LENGTH]u8 = undefined;
    var todo = n;
    while (todo > 0) {
        const m = if (todo < LINE_LENGTH) todo else LINE_LENGTH;
        for (0..m) |i| {
            line[i] = selectRandom(genelist, rng);
        }
        try out.writeAll(line[0..m]);
        try out.writeByte('\n');
        todo -= m;
    }
}

fn makeRepeatFasta(
    id: []const u8,
    desc: []const u8,
    s: []const u8,
    n: usize,
    out: *std.Io.Writer,
) !void {
    try out.print(">{s} {s}\n", .{ id, desc });
    var line: [LINE_LENGTH]u8 = undefined;
    var pos: usize = 0;
    var produced: usize = 0;
    while (produced < n) {
        const m = if (n - produced < LINE_LENGTH) n - produced else LINE_LENGTH;
        for (0..m) |i| {
            line[i] = s[pos];
            pos += 1;
            if (pos == s.len) pos = 0;
        }
        try out.writeAll(line[0..m]);
        try out.writeByte('\n');
        produced += m;
    }
}

const ALU = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA";

fn parseArg(init: std.process.Init, default: usize) usize {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return default;
    if (args.len > 1) return std.fmt.parseInt(usize, args[1], 10) catch default;
    return default;
}

pub fn main(init: std.process.Init) !void {
    const n = parseArg(init, 1000000);

    var iub = [_]AminoAcid{
        .{ .c = 'a', .p = 0.27 }, .{ .c = 'c', .p = 0.12 },
        .{ .c = 'g', .p = 0.12 }, .{ .c = 't', .p = 0.27 },
        .{ .c = 'B', .p = 0.02 }, .{ .c = 'D', .p = 0.02 },
        .{ .c = 'H', .p = 0.02 }, .{ .c = 'K', .p = 0.02 },
        .{ .c = 'M', .p = 0.02 }, .{ .c = 'N', .p = 0.02 },
        .{ .c = 'R', .p = 0.02 }, .{ .c = 'S', .p = 0.02 },
        .{ .c = 'V', .p = 0.02 }, .{ .c = 'W', .p = 0.02 },
        .{ .c = 'Y', .p = 0.02 },
    };
    var homo = [_]AminoAcid{
        .{ .c = 'a', .p = 0.3029549426680 },
        .{ .c = 'c', .p = 0.1979883004921 },
        .{ .c = 'g', .p = 0.1975473066391 },
        .{ .c = 't', .p = 0.3015094502008 },
    };
    makeCumulative(&iub);
    makeCumulative(&homo);

    var out_buf: [65536]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;
    var rng = Rng{};
    try makeRepeatFasta("ONE", "Homo sapiens alu", ALU, n * 2, out);
    try makeRandomFasta("TWO", "IUB ambiguity codes", &iub, n * 3, &rng, out);
    try makeRandomFasta("THREE", "Homo sapiens frequency", &homo, n * 5, &rng, out);
    try out.flush();
}

// CLBG benchmark: k-nucleotide (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

const Entry = struct {
    key: u64,
    count: u32,
};

fn baseTable() [256]u8 {
    var table: [256]u8 = undefined;
    for (0..256) |i| table[i] = 3;
    table['A'] = 0;
    table['a'] = 0;
    table['C'] = 1;
    table['c'] = 1;
    table['G'] = 2;
    table['g'] = 2;
    table['T'] = 3;
    table['t'] = 3;
    return table;
}

fn encodeTarget(target: []const u8, table: *const [256]u8) u64 {
    var key: u64 = 0;
    for (target) |ch| key = (key << 2) | table[ch];
    return key;
}

fn buildCounts(alloc: std.mem.Allocator, seq: []const u8, k: usize) !std.AutoHashMap(u64, u32) {
    var counts = std.AutoHashMap(u64, u32).init(alloc);
    errdefer counts.deinit();
    const mask: u64 = (@as(u64, 1) << @intCast(2 * k)) - 1;
    var key: u64 = 0;
    for (seq, 0..) |b, i| {
        key = ((key << 2) & mask) | b;
        if (i + 1 >= k) {
            const gop = try counts.getOrPut(key);
            if (gop.found_existing) {
                gop.value_ptr.* += 1;
            } else {
                gop.value_ptr.* = 1;
            }
        }
    }
    return counts;
}

fn writeFrequencies(
    alloc: std.mem.Allocator,
    out: *std.Io.Writer,
    counts: *const std.AutoHashMap(u64, u32),
    k: usize,
    total: usize,
) !void {
    var entries: std.ArrayList(Entry) = .empty;
    defer entries.deinit(alloc);
    try entries.ensureTotalCapacity(alloc, counts.count());
    var it = counts.iterator();
    while (it.next()) |e| {
        entries.appendAssumeCapacity(.{ .key = e.key_ptr.*, .count = e.value_ptr.* });
    }
    std.mem.sort(Entry, entries.items, {}, struct {
        fn less(_: void, a: Entry, b: Entry) bool {
            if (a.count != b.count) return a.count > b.count;
            return a.key < b.key;
        }
    }.less);

    const bases = "ACGT";
    var oligo: [32]u8 = undefined;
    const denominator = @as(f64, @floatFromInt(total - k + 1));
    for (entries.items) |e| {
        var x = e.key;
        var j: usize = k;
        while (j > 0) {
            j -= 1;
            oligo[j] = bases[@intCast(x & 3)];
            x >>= 2;
        }
        const pct = 100.0 * @as(f64, @floatFromInt(e.count)) / denominator;
        try out.print("{s} {d:.3}\n", .{ oligo[0..k], pct });
    }
}

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    const table = baseTable();

    var in_buf: [1 << 16]u8 = undefined;
    var r = std.Io.File.stdin().readerStreaming(init.io, &in_buf);
    const input = &r.interface;

    var seq: std.ArrayList(u8) = .empty;
    defer seq.deinit(alloc);
    try seq.ensureTotalCapacity(alloc, 1 << 20);
    var in_three = false;

    while (try input.takeDelimiter('\n')) |raw_line| {
        var line = raw_line;
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        if (line.len > 0 and line[0] == '>') {
            if (in_three) break;
            if (std.mem.startsWith(u8, line, ">THREE")) in_three = true;
            continue;
        }
        if (in_three) {
            try seq.ensureUnusedCapacity(alloc, line.len);
            for (line) |ch| {
                seq.appendAssumeCapacity(table[ch]);
            }
        }
    }

    var out_buf: [1 << 16]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;

    {
        var counts = try buildCounts(alloc, seq.items, 1);
        defer counts.deinit();
        try writeFrequencies(alloc, out, &counts, 1, seq.items.len);
        try out.writeByte('\n');
    }
    {
        var counts = try buildCounts(alloc, seq.items, 2);
        defer counts.deinit();
        try writeFrequencies(alloc, out, &counts, 2, seq.items.len);
        try out.writeByte('\n');
    }

    const targets = [_][]const u8{ "GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT" };
    const lengths = [_]usize{ 3, 4, 6, 12, 18 };
    for (targets, lengths) |target, k| {
        var counts = try buildCounts(alloc, seq.items, k);
        defer counts.deinit();
        const count: u32 = counts.get(encodeTarget(target, &table)) orelse 0;
        try out.print("{d}\t{s}\n", .{ count, target });
    }
    try out.flush();
}

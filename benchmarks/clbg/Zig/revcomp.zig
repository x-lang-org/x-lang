// CLBG benchmark: reverse-complement (Zig, single-threaded, Zig 0.17 std)

const std = @import("std");

var complement: [256]u8 = undefined;

fn initComplement() void {
    for (0..256) |i| complement[i] = @intCast(i);
    const from = "ACGTUMRWSYKVHDBNacgtumrwsykvhdbn";
    const to = "TGCAAKYWSRMBDHVNTGCAAKYWSRMBDHVN";
    for (from, to) |f, t| {
        complement[f] = t;
    }
}

fn writeSequence(seq: []const u8, out: *std.Io.Writer) !void {
    var obuf: [1 << 16]u8 = undefined;
    var olen: usize = 0;
    var i = seq.len;
    while (i > 0) {
        var col: usize = 0;
        while (i > 0 and col < 60) {
            i -= 1;
            obuf[olen] = complement[seq[i]];
            olen += 1;
            col += 1;
        }
        obuf[olen] = '\n';
        olen += 1;
        if (olen + 64 > obuf.len) {
            try out.writeAll(obuf[0..olen]);
            olen = 0;
        }
    }
    if (olen > 0) try out.writeAll(obuf[0..olen]);
}

pub fn main(init: std.process.Init) !void {
    initComplement();
    const alloc = init.gpa;

    var in_buf: [1 << 16]u8 = undefined;
    var r = std.Io.File.stdin().readerStreaming(init.io, &in_buf);
    const input = &r.interface;

    var out_buf: [1 << 16]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;

    var seq: std.ArrayList(u8) = .empty;
    defer seq.deinit(alloc);
    var have_seq = false;

    while (try input.takeDelimiter('\n')) |raw_line| {
        var line = raw_line;
        if (line.len > 0 and line[line.len - 1] == '\r') {
            line = line[0 .. line.len - 1];
        }
        if (line.len > 0 and line[0] == '>') {
            if (have_seq) {
                try writeSequence(seq.items, out);
                seq.clearRetainingCapacity();
            }
            try out.writeAll(line);
            try out.writeByte('\n');
            have_seq = true;
        } else if (have_seq) {
            try seq.appendSlice(alloc, line);
        }
    }
    if (have_seq) try writeSequence(seq.items, out);
    try out.flush();
}

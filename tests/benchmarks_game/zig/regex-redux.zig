//! Regex-redux benchmark — Zig reference implementation.
//!
//! Mirrors regex-redux.c exactly, including the hand-written simplified
//! matcher: a pattern is split on every top-level '|', each alternative is
//! matched as a fixed-length sequence of literals and [...] classes, and the
//! non-overlapping counts of the alternatives are summed. No real regex
//! engine is used, matching the X runtime's semantics.
const std = @import("std");
const builtin = @import("builtin");

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn fgets(buf: [*]u8, n: c_int, stream: ?*anyopaque) ?[*]u8;
extern "c" fn strlen(s: [*:0]const u8) usize;

// Windows declares `stdin` as a macro over __acrt_iob_func(0); the other
// targets provide a real C global of the same name.
extern "c" fn __acrt_iob_func(index: c_uint) *anyopaque;

fn stdin_stream() ?*anyopaque {
    if (comptime builtin.os.tag == .windows) {
        return __acrt_iob_func(0);
    } else {
        const C = struct {
            extern "c" var stdin: ?*anyopaque;
        };
        return C.stdin;
    }
}

/// C malloc semantics via the libc allocator (the build links `-lc`). The C
/// baseline allocates through malloc and the allocation cost is part of the
/// workload, so std.heap.page_allocator is deliberately not used here.
fn c_malloc(n: usize) [*]u8 {
    return (std.heap.c_allocator.alloc(u8, n) catch unreachable).ptr;
}

/// C realloc semantics: grow an n-byte block to `new_n` bytes.
fn c_realloc(p: [*]u8, n: usize, new_n: usize) [*]u8 {
    return (std.heap.c_allocator.realloc(p[0..n], new_n) catch unreachable).ptr;
}

fn ensure(buf: *[*]u8, cap: *usize, need: usize) void {
    if (need <= cap.*) return;
    const old_cap = cap.*;
    while (cap.* < need) cap.* *= 2;
    buf.* = c_realloc(buf.*, old_cap, cap.*);
}

const Item = struct {
    is_class: bool,
    ch: u8,
    bits: [32]u8,
};

/// strtok-like split on '|' (empty fields skipped), in place.
fn split_alts(dup: [*]u8, toks: *[64][*]u8, max: usize) usize {
    var n: usize = 0;
    var p: [*]u8 = dup;
    while (p[0] != 0) {
        while (p[0] == '|') p += 1;
        if (p[0] == 0) break;
        const start = p;
        while (p[0] != 0 and p[0] != '|') p += 1;
        if (p[0] == '|') {
            p[0] = 0;
            p += 1;
        }
        if (n < max) {
            toks[n] = start;
            n += 1;
        }
    }
    return n;
}

fn parse_items(pat: [*]const u8, items: *[64]Item, max: usize) usize {
    var n: usize = 0;
    var p = pat;
    while (p[0] != 0 and n < max) {
        if (p[0] == '[') {
            p += 1;
            items[n].bits = @splat(0);
            items[n].is_class = true;
            items[n].ch = 0;
            while (p[0] != 0 and p[0] != ']') {
                const c = p[0];
                items[n].bits[c >> 3] |= @as(u8, 1) << @intCast(c & 7);
                p += 1;
            }
            if (p[0] == ']') p += 1;
            n += 1;
        } else {
            items[n].is_class = false;
            items[n].ch = p[0];
            items[n].bits = @splat(0);
            n += 1;
            p += 1;
        }
    }
    return n;
}

fn match_at(text: [*]const u8, tlen: usize, pos: usize, items: []const Item) bool {
    const n = items.len;
    if (pos + n > tlen) return false;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const c = text[pos + i];
        if (items[i].is_class) {
            if (!((items[i].bits[c >> 3] >> @intCast(c & 7)) & 1 != 0)) return false;
        } else if (c != items[i].ch) {
            return false;
        }
    }
    return true;
}

fn count_one(text: [*]const u8, tlen: usize, pattern: [*:0]const u8) i64 {
    const plen = strlen(pattern);
    const dup_slice = std.heap.c_allocator.alloc(u8, plen + 1) catch unreachable;
    const dup: [*]u8 = dup_slice.ptr;
    var i: usize = 0;
    while (i <= plen) : (i += 1) dup[i] = pattern[i];
    var toks: [64][*]u8 = undefined;
    const nalt = split_alts(dup, &toks, 64);
    var total: i64 = 0;

    var a: usize = 0;
    while (a < nalt) : (a += 1) {
        var items: [64]Item = undefined;
        const n = parse_items(toks[a], &items, 64);
        if (n == 0) continue;
        var ti: usize = 0;
        while (ti + n <= tlen) {
            if (match_at(text, tlen, ti, items[0..n])) {
                total += 1;
                ti += n;
            } else {
                ti += 1;
            }
        }
    }
    std.heap.c_allocator.free(dup_slice);
    return total;
}

const Owned = struct { ptr: [*]u8, cap: usize };

fn replace_all(text: [*]const u8, pattern: [*:0]const u8, replacement: [*:0]const u8) Owned {
    const tlen = strlen(@ptrCast(text));
    const plen = strlen(pattern);
    const dup_slice = std.heap.c_allocator.alloc(u8, plen + 1) catch unreachable;
    const dup: [*]u8 = dup_slice.ptr;
    var i: usize = 0;
    while (i <= plen) : (i += 1) dup[i] = pattern[i];
    var toks: [64][*]u8 = undefined;
    const nalt = split_alts(dup, &toks, 64);

    var items: [64][64]Item = undefined;
    var lens: [64]usize = undefined;
    var a: usize = 0;
    while (a < nalt) : (a += 1) {
        lens[a] = parse_items(toks[a], &items[a], 64);
    }

    const rlen = strlen(replacement);
    var cap: usize = tlen + rlen * 8 + 64;
    var out: [*]u8 = c_malloc(cap);
    var olen: usize = 0;
    var ip: usize = 0;
    while (ip < tlen) {
        var matched = false;
        var ai: usize = 0;
        while (ai < nalt) : (ai += 1) {
            const n = lens[ai];
            if (n > 0 and match_at(text, tlen, ip, items[ai][0..n])) {
                ensure(&out, &cap, olen + rlen + 1);
                var j: usize = 0;
                while (j < rlen) : (j += 1) out[olen + j] = replacement[j];
                olen += rlen;
                ip += n;
                matched = true;
                break;
            }
        }
        if (!matched) {
            ensure(&out, &cap, olen + 2);
            out[olen] = text[ip];
            olen += 1;
            ip += 1;
        }
    }
    ensure(&out, &cap, olen + 1);
    out[olen] = 0;
    std.heap.c_allocator.free(dup_slice);
    return .{ .ptr = out, .cap = cap };
}

fn append(buf: *[*]u8, len: *usize, cap: *usize, s: [*]const u8, n: usize) void {
    if (len.* + n + 1 > cap.*) {
        const old_cap = cap.*;
        while (len.* + n + 1 > cap.*) cap.* *= 2;
        buf.* = c_realloc(buf.*, old_cap, cap.*);
    }
    var i: usize = 0;
    while (i < n) : (i += 1) buf.*[len.* + i] = s[i];
    len.* += n;
    buf.*[len.*] = 0;
}

const patterns = [9][*:0]const u8{
    "agggtaaa|tttaccct",
    "[cgt]gggtaaa|tttaccc[acg]",
    "a[act]ggtaaa|tttacc[agt]t",
    "ag[act]gtaaa|tttac[agt]ct",
    "agg[act]taaa|ttta[agt]cct",
    "aggg[acg]aaa|ttt[cgt]ccct",
    "agggt[cgt]aa|tt[acg]accct",
    "agggta[cgt]a|t[acg]taccct",
    "agggtaa[cgt]|[acg]ttaccct",
};

const from = [11][*:0]const u8{ "B", "D", "H", "K", "M", "N", "R", "S", "V", "W", "Y" };
const to = [11][*:0]const u8{
    "(c|g|t)", "(a|g|t)", "(a|c|t)", "(g|t)", "(a|c)", "(a|c|g|t)",
    "(a|g)",   "(c|g)",   "(a|c|g)", "(a|t)", "(c|t)",
};

pub fn main() void {
    const line_cap: usize = 1 << 20;
    const line: [*]u8 = c_malloc(line_cap);

    var seq_cap: usize = 1 << 16;
    var seq_len: usize = 0;
    var seq: [*]u8 = c_malloc(seq_cap);
    seq[0] = 0;

    var initial_len: i64 = 0;
    while (fgets(line, @intCast(line_cap), stdin_stream())) |_| {
        var len = strlen(@ptrCast(line));
        while (len > 0 and (line[len - 1] == '\n' or line[len - 1] == '\r')) {
            len -= 1;
            line[len] = 0;
        }
        if (len > 0) {
            initial_len += @as(i64, @intCast(len)) + 1;
            if (line[0] != '>') append(&seq, &seq_len, &seq_cap, line, len);
        } else {
            initial_len += 1;
        }
    }

    const clean_len: i64 = @intCast(seq_len);

    var i: usize = 0;
    while (i < patterns.len) : (i += 1) {
        _ = printf("%s %lld\n", patterns[i], @as(c_longlong, count_one(seq, seq_len, patterns[i])));
    }

    var replaced = seq;
    var replaced_cap = seq_cap;
    var replaced_own = false;
    for (from, to) |f, t| {
        const next = replace_all(replaced, f, t);
        if (replaced_own) std.heap.c_allocator.free(replaced[0..replaced_cap]);
        replaced = next.ptr;
        replaced_cap = next.cap;
        replaced_own = true;
    }

    _ = printf("\n%lld\n%lld\n%zu\n", @as(c_longlong, initial_len), @as(c_longlong, clean_len), strlen(@ptrCast(replaced)));

    if (replaced_own) std.heap.c_allocator.free(replaced[0..replaced_cap]);
    std.heap.c_allocator.free(seq[0..seq_cap]);
    std.heap.c_allocator.free(line[0..line_cap]);
}

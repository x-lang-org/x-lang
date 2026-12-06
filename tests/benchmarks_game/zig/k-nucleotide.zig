//! K-nucleotide benchmark — Zig reference implementation.
//!
//! Mirrors k-nucleotide.c exactly: k-mers are materialised as short strings
//! and counted in an FNV-1a-hashed open-addressing table; key bytes live in a
//! bump arena (an ArenaAllocator) so the table never frees individual keys.
//! The sequence is read from stdin with C's fgets blank-line semantics.
const std = @import("std");
const builtin = @import("builtin");

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn floor(x: f64) f64;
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

/// C malloc semantics via the libc allocator (the build links `-lc`), so the
/// sequence and line buffers follow the same malloc/realloc growth pattern
/// as the C reference; the allocation cost is part of the workload.
fn c_malloc(n: usize) [*]u8 {
    return (std.heap.c_allocator.alloc(u8, n) catch unreachable).ptr;
}

fn c_realloc(p: [*]u8, n: usize, new_n: usize) [*]u8 {
    return (std.heap.c_allocator.realloc(p[0..n], new_n) catch unreachable).ptr;
}

const Slot = struct {
    key: ?[*]u8, // null = empty
    count: i64,
    hash: u64,
};

const Table = struct {
    slots: []Slot,
    k: usize,
};

// Allocation pattern mirrors the C reference: the slot array is one fresh
// calloc-like block per k (from the libc allocator, since the build links
// `-lc`), and key bytes are bump-allocated and never individually freed. An
// ArenaAllocator provides that bump allocation for the keys.
var arena_state: std.heap.ArenaAllocator = undefined;

const hash_offset: u64 = 1469598103934665603;
const hash_prime: u64 = 1099511628211;

fn hash_bytes(s: [*]const u8, n: usize) u64 {
    var h: u64 = hash_offset;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        h ^= @as(u64, s[i]);
        h *%= hash_prime;
    }
    return h;
}

fn next_pow2(x: usize) usize {
    var p: usize = 1;
    while (p < x) p <<= 1;
    return p;
}

fn table_init(t: *Table, cap: usize, k: usize) void {
    t.k = k;
    t.slots = std.heap.c_allocator.alloc(Slot, cap) catch unreachable;
    for (t.slots) |*s| {
        s.key = null;
        s.count = 0;
        s.hash = 0;
    }
}

fn table_free(t: *Table) void {
    std.heap.c_allocator.free(t.slots);
}

fn table_add(t: *Table, key: [*]const u8, h: u64) void {
    const mask = t.slots.len - 1;
    var idx = @as(usize, @truncate(h)) & mask;
    while (true) {
        const s = &t.slots[idx];
        if (s.key == null) {
            const copy: [*]u8 = @ptrCast(arena_state.allocator().alloc(u8, t.k + 1) catch unreachable);
            var i: usize = 0;
            while (i < t.k) : (i += 1) copy[i] = key[i];
            copy[t.k] = 0;
            s.key = copy;
            s.hash = h;
            s.count = 1;
            return;
        }
        if (s.hash == h) {
            var same = true;
            const kp = s.key.?;
            var i: usize = 0;
            while (i < t.k) : (i += 1) {
                if (kp[i] != key[i]) {
                    same = false;
                    break;
                }
            }
            if (same) {
                s.count += 1;
                return;
            }
        }
        idx = (idx + 1) & mask;
    }
}

fn table_get(t: *const Table, key: [*]const u8) i64 {
    const mask = t.slots.len - 1;
    const h = hash_bytes(key, t.k);
    var idx = @as(usize, @truncate(h)) & mask;
    while (true) {
        const s = &t.slots[idx];
        if (s.key == null) return 0;
        if (s.hash == h) {
            var same = true;
            const kp = s.key.?;
            var i: usize = 0;
            while (i < t.k) : (i += 1) {
                if (kp[i] != key[i]) {
                    same = false;
                    break;
                }
            }
            if (same) return s.count;
        }
        idx = (idx + 1) & mask;
    }
}

/// Mirrors C's format_float_3: absolute value, add 0.0005, truncate with
/// floor, then extract three fractional digits. The C reference never prints a
/// sign here, so neither does this version.
fn format_float_3(comptime cap: usize, x: f64) [cap:0]u8 {
    var out: [cap:0]u8 = undefined;
    var v = x;
    if (v < 0.0) v = -v;
    v = v + 0.0005;
    const ip: i64 = @intFromFloat(floor(v));
    var pos: usize = 0;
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
    }
    var k: usize = n;
    while (k > 0) : (k -= 1) {
        out[pos] = tmp[k - 1];
        pos += 1;
    }
    out[pos] = '.';
    pos += 1;
    var fp = v - @as(f64, @floatFromInt(ip));
    var i: usize = 0;
    while (i < 3) : (i += 1) {
        fp = fp * 10.0;
        const digit: i64 = @intFromFloat(floor(fp));
        out[pos] = @intCast('0' + @as(u8, @intCast(digit)));
        pos += 1;
        fp = fp - @as(f64, @floatFromInt(digit));
    }
    out[pos] = 0;
    return out;
}

const Entry = struct {
    key: [8]u8,
    count: i64,
};

fn cmp_entries(_: void, a: Entry, b: Entry) bool {
    if (a.count != b.count) return a.count > b.count;
    // strcmp: compare NUL-terminated keys byte by byte.
    var i: usize = 0;
    while (true) : (i += 1) {
        if (a.key[i] != b.key[i]) return @as(u8, a.key[i]) < b.key[i];
        if (a.key[i] == 0) return false;
    }
}

const BASE_CHARS = "ACGT";

fn print_sorted(t: *const Table, k: usize, total: f64) void {
    var entries: [64]Entry = undefined;
    var n: usize = 0;
    var a: usize = 0;
    while (a < 4) : (a += 1) {
        const nb: usize = if (k == 2) 4 else 1;
        var b: usize = 0;
        while (b < nb) : (b += 1) {
            entries[n].key = @splat(0);
            entries[n].key[0] = BASE_CHARS[a];
            if (k == 2) {
                entries[n].key[1] = BASE_CHARS[b];
            }
            entries[n].count = table_get(t, @as([*]const u8, @ptrCast(&entries[n].key)));
            n += 1;
        }
    }
    std.mem.sort(Entry, entries[0..n], {}, cmp_entries);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        if (entries[i].count > 0) {
            const pct = format_float_3(32, @as(f64, @floatFromInt(entries[i].count)) * 100.0 / total);
            _ = printf("%s %s\n", @as([*:0]const u8, @ptrCast(&entries[i].key)), @as([*:0]const u8, @ptrCast(&pct)));
        }
    }
    _ = printf("\n");
}

fn print_count(t: *const Table, key_str: [*:0]const u8) void {
    _ = printf("%lld %s\n", @as(c_longlong, table_get(t, @as([*]const u8, @ptrCast(key_str)))), key_str);
}

fn count_k(seq: [*]const u8, len: usize, comptime k: usize, t: *Table, arena: *std.heap.ArenaAllocator) void {
    const positions = if (len >= k) len - k + 1 else 0;
    var want = next_pow2(positions * 2 + 1);
    if (want < 16) want = 16;
    // The C reference callocs a fresh table per k and frees the previous one;
    // keys, bump-allocated in the arena, are reset at the same point.
    _ = arena.reset(.retain_capacity);
    table_init(t, want, k);
    var kmer: [32]u8 = @splat(0);
    var pos: usize = 0;
    while (pos + k <= len) : (pos += 1) {
        var i: usize = 0;
        while (i < k) : (i += 1) kmer[i] = seq[pos + i];
        kmer[k] = 0;
        table_add(t, &kmer, hash_bytes(&kmer, k));
    }
}

pub fn main() void {
    // The C bump arena is malloc-backed; back the key arena with the libc
    // allocator (linked via `-lc`) for the same chunking behaviour.
    arena_state = std.heap.ArenaAllocator.init(std.heap.c_allocator);

    const line_cap: usize = 1 << 20;
    const line: [*]u8 = c_malloc(line_cap);

    var seq_cap: usize = 1 << 16;
    var seq_len: usize = 0;
    var seq: [*]u8 = c_malloc(seq_cap);

    var reading = false;
    while (fgets(line, @intCast(line_cap), stdin_stream())) |_| {
        var len = strlen(@ptrCast(line));
        while (len > 0 and (line[len - 1] == '\n' or line[len - 1] == '\r')) {
            len -= 1;
            line[len] = 0;
        }
        if (len == 0) continue;
        if (line[0] == '>') {
            reading = strncmp_three(line);
        } else if (reading) {
            if (seq_len + len > seq_cap) {
                const old_cap = seq_cap;
                while (seq_len + len > seq_cap) seq_cap *= 2;
                seq = c_realloc(seq, old_cap, seq_cap);
            }
            var i: usize = 0;
            while (i < len) : (i += 1) {
                var c: u8 = line[i];
                if (c == 'a') c = 'A' else if (c == 'c') c = 'C' else if (c == 'g') c = 'G' else if (c == 't') c = 'T';
                seq[seq_len] = c;
                seq_len += 1;
            }
        }
    }

    const total: f64 = @floatFromInt(seq_len);
    if (total > 0.0) {
        var t: Table = undefined;

        count_k(seq, seq_len, 1, &t, &arena_state);
        print_sorted(&t, 1, total);
        table_free(&t);

        count_k(seq, seq_len, 2, &t, &arena_state);
        print_sorted(&t, 2, total - 1.0);
        table_free(&t);

        const qk = [_]usize{ 3, 4, 6, 12, 18 };
        const q = [_][*:0]const u8{ "GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT" };
        for (qk, q) |k, key| {
            switch (k) {
                3 => count_k(seq, seq_len, 3, &t, &arena_state),
                4 => count_k(seq, seq_len, 4, &t, &arena_state),
                6 => count_k(seq, seq_len, 6, &t, &arena_state),
                12 => count_k(seq, seq_len, 12, &t, &arena_state),
                18 => count_k(seq, seq_len, 18, &t, &arena_state),
                else => unreachable,
            }
            print_count(&t, key);
            table_free(&t);
        }
    }

    std.heap.c_allocator.free(seq[0..seq_cap]);
    std.heap.c_allocator.free(line[0..line_cap]);
}

/// C's `strncmp(line, ">THREE", 6) == 0` for a NUL-terminated line.
fn strncmp_three(line: [*]const u8) bool {
    const prefix = ">THREE";
    var i: usize = 0;
    while (i < prefix.len) : (i += 1) {
        if (line[i] != prefix[i]) return false;
        if (line[i] == 0) return false;
    }
    return true;
}

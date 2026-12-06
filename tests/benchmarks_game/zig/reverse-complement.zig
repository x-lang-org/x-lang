//! Reverse-complement benchmark — Zig reference implementation.
//!
//! Same record handling, 256-byte complement table and 60-column wrapping as
//! reverse-complement.c. The sequence is read from stdin with C's fgets
//! blank-line semantics; a record is printed when its '>' header arrives.
const std = @import("std");
const builtin = @import("builtin");

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn putchar(c: i32) c_int;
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

/// C malloc/realloc semantics via the libc allocator (the build links `-lc`),
/// matching the C reference's sequence and line buffer growth.
fn c_malloc(n: usize) [*]u8 {
    return (std.heap.c_allocator.alloc(u8, n) catch unreachable).ptr;
}

fn c_realloc(p: [*]u8, n: usize, new_n: usize) [*]u8 {
    return (std.heap.c_allocator.realloc(p[0..n], new_n) catch unreachable).ptr;
}

var complement: [256]u8 = undefined;

fn init_complement() void {
    var i: u8 = 0;
    while (true) : (i +%= 1) {
        complement[i] = i;
        if (i == 255) break;
    }
    complement['A'] = 'T';
    complement['a'] = 'T';
    complement['T'] = 'A';
    complement['t'] = 'A';
    complement['U'] = 'A';
    complement['u'] = 'A';
    complement['C'] = 'G';
    complement['c'] = 'G';
    complement['G'] = 'C';
    complement['g'] = 'C';
    complement['R'] = 'Y';
    complement['r'] = 'Y';
    complement['Y'] = 'R';
    complement['y'] = 'R';
    complement['S'] = 'S';
    complement['s'] = 'S';
    complement['W'] = 'W';
    complement['w'] = 'W';
    complement['K'] = 'M';
    complement['k'] = 'M';
    complement['M'] = 'K';
    complement['m'] = 'K';
    complement['B'] = 'V';
    complement['b'] = 'V';
    complement['D'] = 'H';
    complement['d'] = 'H';
    complement['H'] = 'D';
    complement['h'] = 'D';
    complement['V'] = 'B';
    complement['v'] = 'B';
    complement['N'] = 'N';
    complement['n'] = 'N';
}

fn print_reverse_complement(seq: [*]const u8, len: usize) void {
    var line: usize = 0;
    var i = len;
    while (i > 0) {
        i -= 1;
        _ = putchar(complement[seq[i]]);
        line += 1;
        if (line == 60) {
            _ = putchar('\n');
            line = 0;
        }
    }
    if (line > 0) _ = putchar('\n');
}

pub fn main() void {
    init_complement();

    const cap: usize = 1 << 20;
    const line: [*]u8 = c_malloc(cap);
    var seq_cap: usize = 1 << 20;
    var seq_len: usize = 0;
    var seq: [*]u8 = c_malloc(seq_cap);

    while (fgets(line, @intCast(cap), stdin_stream())) |_| {
        var len = strlen(@ptrCast(line));
        while (len > 0 and (line[len - 1] == '\n' or line[len - 1] == '\r')) {
            len -= 1;
            line[len] = 0;
        }
        if (len == 0) continue;

        if (line[0] == '>') {
            print_reverse_complement(seq, seq_len);
            seq_len = 0;
            _ = printf("%s\n", @as([*:0]const u8, @ptrCast(line)));
        } else {
            if (seq_len + len > seq_cap) {
                const old_cap = seq_cap;
                while (seq_len + len > seq_cap) seq_cap *= 2;
                seq = c_realloc(seq, old_cap, seq_cap);
            }
            var i: usize = 0;
            while (i < len) : (i += 1) seq[seq_len + i] = line[i];
            seq_len += len;
        }
    }
    print_reverse_complement(seq, seq_len);

    std.heap.c_allocator.free(seq[0..seq_cap]);
    std.heap.c_allocator.free(line[0..cap]);
}

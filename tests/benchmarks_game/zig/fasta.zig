//! Fasta DNA sequence generator — Zig reference implementation.
//!
//! Same generator, probabilities, LCG state and 60-column wrapping as
//! fasta.c. Scale is a top-level `const` the harness rewrites textually, the
//! same way it rewrites the C `-D` macros and the X source.
const N_BASES: usize = 1000;

extern "c" fn printf(fmt: [*:0]const u8, ...) c_int;
extern "c" fn putchar(c: i32) c_int;

const ALU =
    "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA";

const IUB_CHARS = "acgtBDHKMNRSVWY";
const IUB_PROBS = [_]f64{ 0.27, 0.39, 0.51, 0.78, 0.80, 0.82, 0.84, 0.86, 0.88, 0.90, 0.92, 0.94, 0.96, 0.98, 1.00 };
const HOMO_CHARS = "acgt";
const HOMO_PROBS = [_]f64{ 0.3029549426680, 0.5009432431601, 0.6984905497992, 1.0000000000000 };

fn next_random(state: *i64) f64 {
    var last = state.*;
    // C's `%` on non-negative operands: truncating remainder.
    const next = @mod(last * 3877 + 29573, 139968);
    last = next;
    state.* = next;
    return @as(f64, @floatFromInt(next)) / 139968.0;
}

fn select_random(chars: []const u8, probs: []const f64, state: *i64) u8 {
    const r = next_random(state);
    for (chars, probs) |ch, p| {
        if (r < p) return ch;
    }
    return chars[chars.len - 1];
}

fn make_repeated_fasta(desc: [*:0]const u8, alu: []const u8, n: usize) void {
    _ = printf("%s\n", desc);
    const alu_len = alu.len;
    var i: usize = 0;
    var line: usize = 0;
    while (i < n) : (i += 1) {
        _ = putchar(alu[i % alu_len]);
        line += 1;
        if (line == 60) {
            _ = putchar('\n');
            line = 0;
        }
    }
    if (line > 0) _ = putchar('\n');
}

fn make_random_fasta(desc: [*:0]const u8, chars: []const u8, probs: []const f64, n: usize, state: *i64) void {
    _ = printf("%s\n", desc);
    var i: usize = 0;
    var line: usize = 0;
    while (i < n) : (i += 1) {
        _ = putchar(select_random(chars, probs, state));
        line += 1;
        if (line == 60) {
            _ = putchar('\n');
            line = 0;
        }
    }
    if (line > 0) _ = putchar('\n');
}

pub fn main() void {
    var last_state: i64 = 42;
    const n = N_BASES;

    make_repeated_fasta(">ONE Homo sapiens alu", ALU, n);
    make_random_fasta(">TWO IUB ambiguity codes", IUB_CHARS, &IUB_PROBS, n, &last_state);
    make_random_fasta(">THREE Homo sapiens frequency", HOMO_CHARS, &HOMO_PROBS, n, &last_state);
}

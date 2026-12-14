// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/level2.go
module flate

const L2_TABLE_BITS = 17

const L2_TABLE_SIZE = 1 << L2_TABLE_BITS

// Level 2 uses a similar algorithm to level 1, but with a larger table.
struct FastEncL2 {
    fast_gen: FastGen,
    table: [TableEntry; L2_TABLE_SIZE],
}

function (self_recv: &FastEncL2).add_block(src: [byte]) -> int32 {
    return self_recv.fast_gen.add_block(src)
}

function (self_recv: &FastEncL2).get_fast_gen() -> &FastGen {
    return self_recv.fast_gen.get_fast_gen()
}

function (self_recv: &FastEncL2).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_limited(s, t, src)
}

function (self_recv: &FastEncL2).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_long(s, t, src)
}

function (self_recv: &FastEncL2).reset() {
    self_recv.fast_gen.reset()
}

function (mutable e: &FastEncL2).encode(mutable dst: &Tokens, mutable src: [byte]) {
    const INPUT_MARGIN = 12 - 1
    const MIN_NON_LITERAL_BLOCK_SIZE = 1 + 1 + INPUT_MARGIN
    const HASH_BYTES = 5
    while e.fast_gen.cur >= BUFFER_RESET {
        if e.fast_gen.hist.length() == 0 {
            e.table[..].clear()
            e.fast_gen.cur = MAX_MATCH_OFFSET
            break
        }
        let min_off = e.fast_gen.cur + (e.fast_gen.hist.length() as int32) - MAX_MATCH_OFFSET
        for i in 0..<e.table[..].length() {
            let mutable v = e.table[i].offset
            if v <= min_off {
                v = 0
            } else {
                v = v - e.fast_gen.cur + MAX_MATCH_OFFSET
            }
            e.table[i].offset = v
        }
        e.fast_gen.cur = MAX_MATCH_OFFSET
    }
    let mutable s = e.fast_gen.add_block(src)
    if src.length() < MIN_NON_LITERAL_BLOCK_SIZE {
        dst.n = src.length() as uint16
        return
    }
    src = e.fast_gen.hist
    let mutable next_emit = s
    let s_limit = (src.length() - INPUT_MARGIN) as int32
    let mutable cv = load_le64(src, s)
    loop {
        // When should we start skipping if we haven't found matches in a long while.
        const SKIP_LOG = 5
        const DO_EVERY = 2
        let mutable next_s = s
        let mutable candidate = TableEntry {}
        loop {
            let mutable next_hash = hash_len(cv, L2_TABLE_BITS, HASH_BYTES)
            s = next_s
            next_s = s + DO_EVERY + ((s - next_emit) >> SKIP_LOG)
            if next_s > s_limit {
                jump 'emit_remainder
            }
            candidate = e.table[next_hash]
            let mutable now = load_le64(src, next_s)
            e.table[next_hash] = TableEntry { offset: s + e.fast_gen.cur }
            next_hash = hash_len(now, L2_TABLE_BITS, HASH_BYTES)
            let mutable offset = s - (candidate.offset - e.fast_gen.cur)
            if offset < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, candidate.offset - e.fast_gen.cur) {
                e.table[next_hash] = TableEntry { offset: next_s + e.fast_gen.cur }
                break
            }
            cv = now
            s = next_s
            next_s += 1
            candidate = e.table[next_hash]
            now >>= 8
            e.table[next_hash] = TableEntry { offset: s + e.fast_gen.cur }
            offset = s - (candidate.offset - e.fast_gen.cur)
            if offset < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, candidate.offset - e.fast_gen.cur) {
                break
            }
            cv = now
        }
        loop {
            let mutable t = candidate.offset - e.fast_gen.cur
            let mutable l = e.fast_gen.match_len_long((s + 4) as integer, (t + 4) as integer, src) + 4
            while t > 0 and s > next_emit and src[t - 1] == src[s - 1] {
                s -= 1
                t -= 1
                l += 1
            }
            if next_emit < s {
                for v in src[next_emit..<s] {
                    dst.tokens[dst.n] = v as Token
                    dst.lit_hist[v] += 1
                    dst.n += 1
                }
            }
            dst.add_match_long(l, (s - t - BASE_MATCH_OFFSET) as uint32)
            s += l
            next_emit = s
            if next_s >= s {
                s = next_s + 1
            }
            if s >= s_limit {
                if (s + l + 8) as integer < src.length() {
                    let cv = load_le64(src, s)
                    e.table[hash_len(cv, L2_TABLE_BITS, HASH_BYTES)] = TableEntry { offset: s + e.fast_gen.cur }
                }
                jump 'emit_remainder
            }
            {
                let mutable i = s - l + 2
                while i < s - 5 {
                    let mutable x = load_le64(src, i)
                    let mutable next_hash = hash_len(x, L2_TABLE_BITS, HASH_BYTES)
                    e.table[next_hash] = TableEntry { offset: e.fast_gen.cur + i }
                    x >>= 16
                    next_hash = hash_len(x, L2_TABLE_BITS, HASH_BYTES)
                    e.table[next_hash] = TableEntry { offset: e.fast_gen.cur + i + 2 }
                    x >>= 16
                    next_hash = hash_len(x, L2_TABLE_BITS, HASH_BYTES)
                    e.table[next_hash] = TableEntry { offset: e.fast_gen.cur + i + 4 }
                    i += 7
                }
            }
            let x = load_le64(src, s - 2)
            let o = e.fast_gen.cur + s - 2
            let prev_hash = hash_len(x, L2_TABLE_BITS, HASH_BYTES)
            let prev_hash2 = hash_len(x >> 8, L2_TABLE_BITS, HASH_BYTES)
            e.table[prev_hash] = TableEntry { offset: o }
            e.table[prev_hash2] = TableEntry { offset: o + 1 }
            let curr_hash = hash_len(x >> 16, L2_TABLE_BITS, HASH_BYTES)
            candidate = e.table[curr_hash]
            e.table[curr_hash] = TableEntry { offset: o + 2 }
            let offset = s - (candidate.offset - e.fast_gen.cur)
            if offset > MAX_MATCH_OFFSET or (x >> 16) as uint32 != load_le32(src, candidate.offset - e.fast_gen.cur) {
                cv = x >> 24
                s += 1
                break
            }
        }
    }
    label 'emit_remainder:
    if next_emit as integer < src.length() {
        if dst.n == 0 {
            return
        }
        emit_literals(dst, src[next_emit..])
    }
}

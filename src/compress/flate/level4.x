// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/level4.go
module flate

// Level 4 uses two tables, one for short (4 bytes) and one for long (7 bytes) matches.
struct FastEncL4 {
    fast_gen: FastGen,
    table: [TableEntry; TABLE_SIZE],
    b_table: [TableEntry; TABLE_SIZE],
}

function (self_recv: &FastEncL4).add_block(src: [byte]) -> int32 {
    return self_recv.fast_gen.add_block(src)
}

function (self_recv: &FastEncL4).get_fast_gen() -> &FastGen {
    return self_recv.fast_gen.get_fast_gen()
}

function (self_recv: &FastEncL4).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_limited(s, t, src)
}

function (self_recv: &FastEncL4).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_long(s, t, src)
}

function (self_recv: &FastEncL4).reset() {
    self_recv.fast_gen.reset()
}

function (mutable e: &FastEncL4).encode(mutable dst: &Tokens, mutable src: [byte]) {
    const INPUT_MARGIN = 12 - 1
    const MIN_NON_LITERAL_BLOCK_SIZE = 1 + 1 + INPUT_MARGIN
    const HASH_SHORT_BYTES = 4
    while e.fast_gen.cur >= BUFFER_RESET {
        if e.fast_gen.hist.length() == 0 {
            e.table[..].clear()
            e.b_table[..].clear()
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
        for i in 0..<e.b_table[..].length() {
            let mutable v = e.b_table[i].offset
            if v <= min_off {
                v = 0
            } else {
                v = v - e.fast_gen.cur + MAX_MATCH_OFFSET
            }
            e.b_table[i].offset = v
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
        const SKIP_LOG = 6
        const DO_EVERY = 1
        let mutable next_s = s
        let mutable t: int32 = 0
        loop {
            let next_hash_s = hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)
            let next_hash_l = hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)
            s = next_s
            next_s = s + DO_EVERY + ((s - next_emit) >> SKIP_LOG)
            if next_s > s_limit {
                jump 'emit_remainder
            }
            let s_candidate = e.table[next_hash_s]
            let mutable l_candidate = e.b_table[next_hash_l]
            let next = load_le64(src, next_s)
            let entry = TableEntry { offset: s + e.fast_gen.cur }
            e.table[next_hash_s] = entry
            e.b_table[next_hash_l] = entry
            t = l_candidate.offset - e.fast_gen.cur
            if s - t < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t) {
                break
            }
            t = s_candidate.offset - e.fast_gen.cur
            if s - t < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t) {
                l_candidate = e.b_table[hash_len(next, TABLE_BITS, HASH_LONG_BYTES)]
                let l_off = l_candidate.offset - e.fast_gen.cur
                if next_s - l_off < MAX_MATCH_OFFSET and load_le32(src, l_off) == next as uint32 {
                    let l1 = match_len(src[s + 4..], src[t + 4..])
                    let l2 = match_len(src[next_s + 4..], src[next_s - l_off + 4..])
                    if l2 > l1 {
                        s = next_s
                        t = l_candidate.offset - e.fast_gen.cur
                    }
                }
                break
            }
            cv = next
        }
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
            if (s + 8) as integer < src.length() {
                let cv = load_le64(src, s)
                e.table[hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)] = TableEntry { offset: s + e.fast_gen.cur }
                e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)] = TableEntry { offset: s + e.fast_gen.cur }
            }
            jump 'emit_remainder
        }
        let mutable i = next_s
        if i < s - 1 {
            let cv = load_le64(src, i)
            let t = TableEntry { offset: i + e.fast_gen.cur }
            let t2 = TableEntry { offset: t.offset + 1 }
            e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)] = t
            e.b_table[hash_len(cv >> 8, TABLE_BITS, HASH_LONG_BYTES)] = t2
            e.table[hash_len(cv >> 8, TABLE_BITS, HASH_SHORT_BYTES)] = t2
            i += 3
            while i < s - 1 {
                let cv = load_le64(src, i)
                let t = TableEntry { offset: i + e.fast_gen.cur }
                let t2 = TableEntry { offset: t.offset + 1 }
                e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)] = t
                e.b_table[hash_len(cv >> 8, TABLE_BITS, HASH_LONG_BYTES)] = t2
                e.table[hash_len(cv >> 8, TABLE_BITS, HASH_SHORT_BYTES)] = t2
                i += 3
            }
        }
        let x = load_le64(src, s - 1)
        let o = e.fast_gen.cur + s - 1
        let prev_hash_s = hash_len(x, TABLE_BITS, HASH_SHORT_BYTES)
        let prev_hash_l = hash_len(x, TABLE_BITS, HASH_LONG_BYTES)
        e.table[prev_hash_s] = TableEntry { offset: o }
        e.b_table[prev_hash_l] = TableEntry { offset: o }
        cv = x >> 8
    }
    label 'emit_remainder:
    if next_emit as integer < src.length() {
        if dst.n == 0 {
            return
        }
        emit_literals(dst, src[next_emit..])
    }
}

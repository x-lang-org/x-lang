// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/level5.go
module flate

// Level 5 is similar to level 4, but for long matches two candidates are tested.
// Once a match is found, when it stops it will attempt to find a match that extends further.
struct FastEncL5 {
    fast_gen: FastGen,
    table: [TableEntry; TABLE_SIZE],
    b_table: [TableEntryPrev; TABLE_SIZE],
}

function (self_recv: &FastEncL5).add_block(src: [byte]) -> int32 {
    return self_recv.fast_gen.add_block(src)
}

function (self_recv: &FastEncL5).get_fast_gen() -> &FastGen {
    return self_recv.fast_gen.get_fast_gen()
}

function (self_recv: &FastEncL5).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_limited(s, t, src)
}

function (self_recv: &FastEncL5).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_long(s, t, src)
}

function (self_recv: &FastEncL5).reset() {
    self_recv.fast_gen.reset()
}

function (mutable e: &FastEncL5).encode(mutable dst: &Tokens, mutable src: [byte]) {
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
            let mutable v = e.b_table[i]
            if v.cur.offset <= min_off {
                v.cur.offset = 0
                v.prev.offset = 0
            } else {
                v.cur.offset = v.cur.offset - e.fast_gen.cur + MAX_MATCH_OFFSET
                if v.prev.offset <= min_off {
                    v.prev.offset = 0
                } else {
                    v.prev.offset = v.prev.offset - e.fast_gen.cur + MAX_MATCH_OFFSET
                }
            }
            e.b_table[i] = v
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
        let mutable l: int32 = 0
        let mutable t: int32 = 0
        loop {
            let mutable next_hash_s = hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)
            let mutable next_hash_l = hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)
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
            let mutable e_long = &e.b_table[next_hash_l]
            (e_long.cur, e_long.prev) = (entry, e_long.cur)
            next_hash_s = hash_len(next, TABLE_BITS, HASH_SHORT_BYTES)
            next_hash_l = hash_len(next, TABLE_BITS, HASH_LONG_BYTES)
            t = l_candidate.cur.offset - e.fast_gen.cur
            if s - t < MAX_MATCH_OFFSET {
                if cv as uint32 == load_le32(src, t) {
                    e.table[next_hash_s] = TableEntry { offset: next_s + e.fast_gen.cur }
                    let mutable e_long = &e.b_table[next_hash_l]
                    (e_long.cur, e_long.prev) = (TableEntry { offset: next_s + e.fast_gen.cur }, e_long.cur)
                    let t2 = l_candidate.prev.offset - e.fast_gen.cur
                    if s - t2 < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t2) {
                        l = e.fast_gen.match_len_limited((s + 4) as integer, (t + 4) as integer, src) + 4
                        let ml1 = e.fast_gen.match_len_limited((s + 4) as integer, (t2 + 4) as integer, src) + 4
                        if ml1 > l {
                            t = t2
                            l = ml1
                            break
                        }
                    }
                    break
                }
                t = l_candidate.prev.offset - e.fast_gen.cur
                if s - t < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t) {
                    e.table[next_hash_s] = TableEntry { offset: next_s + e.fast_gen.cur }
                    let mutable e_long = &e.b_table[next_hash_l]
                    (e_long.cur, e_long.prev) = (TableEntry { offset: next_s + e.fast_gen.cur }, e_long.cur)
                    break
                }
            }
            t = s_candidate.offset - e.fast_gen.cur
            if s - t < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t) {
                l = e.fast_gen.match_len_limited((s + 4) as integer, (t + 4) as integer, src) + 4
                l_candidate = e.b_table[next_hash_l]
                e.table[next_hash_s] = TableEntry { offset: next_s + e.fast_gen.cur }
                let mutable e_long = &e.b_table[next_hash_l]
                (e_long.cur, e_long.prev) = (TableEntry { offset: next_s + e.fast_gen.cur }, e_long.cur)
                let mutable t2 = l_candidate.cur.offset - e.fast_gen.cur
                if next_s - t2 < MAX_MATCH_OFFSET {
                    if load_le32(src, t2) == next as uint32 {
                        let ml = e.fast_gen.match_len_limited((next_s + 4) as integer, (t2 + 4) as integer, src) + 4
                        if ml > l {
                            t = t2
                            s = next_s
                            l = ml
                            break
                        }
                    }
                    t2 = l_candidate.prev.offset - e.fast_gen.cur
                    if next_s - t2 < MAX_MATCH_OFFSET and load_le32(src, t2) == next as uint32 {
                        let ml = e.fast_gen.match_len_limited((next_s + 4) as integer, (t2 + 4) as integer, src) + 4
                        if ml > l {
                            t = t2
                            s = next_s
                            l = ml
                            break
                        }
                    }
                }
                break
            }
            cv = next
        }
        if l == 0 {
            l = e.fast_gen.match_len_long((s + 4) as integer, (t + 4) as integer, src) + 4
        } else if l == MAX_MATCH_LENGTH {
            l += e.fast_gen.match_len_long((s + l) as integer, (t + l) as integer, src)
        }
        {
            let s_at = s + l
            if l < 30 and s_at < s_limit {
                // Allow some bytes at the beginning to mismatch.
                // Sweet spot is 2/3 bytes depending on input.
                // 3 is only a little better when it is but sometimes a lot worse.
                // The skipped bytes are tested in Extend backwards,
                // and still picked up as part of the match if they do.
                const SKIP_BEGINNING = 2
                let e_long = e.b_table[hash_len(load_le64(src, s_at), TABLE_BITS, HASH_LONG_BYTES)].cur.offset
                let t2 = e_long - e.fast_gen.cur - l + SKIP_BEGINNING
                let s2 = s + SKIP_BEGINNING
                let off = s2 - t2
                if t2 >= 0 and off < MAX_MATCH_OFFSET and off > 0 {
                    {
                        let l2 = e.fast_gen.match_len_long(s2 as integer, t2 as integer, src)
                        if l2 > l {
                            t = t2
                            l = l2
                            s = s2
                        }
                    }
                }
            }
        }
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
            jump 'emit_remainder
        }
        // Store every 3rd hash in-between.
        const HASH_EVERY = 3
        let mutable i = s - l + 1
        if i < s - 1 {
            let mutable cv = load_le64(src, i)
            let mutable t = TableEntry { offset: i + e.fast_gen.cur }
            e.table[hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)] = t
            let mutable e_long = &e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)]
            (e_long.cur, e_long.prev) = (t, e_long.cur)
            cv >>= 8
            t = TableEntry { offset: t.offset + 1 }
            e_long = &e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)]
            (e_long.cur, e_long.prev) = (t, e_long.cur)
            cv >>= 8
            t = TableEntry { offset: t.offset + 1 }
            e.table[hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)] = t
            i += 4
            while i < s - 1 {
                let cv = load_le64(src, i)
                let t = TableEntry { offset: i + e.fast_gen.cur }
                let t2 = TableEntry { offset: t.offset + 1 }
                let mutable e_long = &e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)]
                (e_long.cur, e_long.prev) = (t, e_long.cur)
                e.table[hash_len(cv >> 8, TABLE_BITS, HASH_SHORT_BYTES)] = t2
                i += HASH_EVERY
            }
        }
        let x = load_le64(src, s - 1)
        let o = e.fast_gen.cur + s - 1
        let prev_hash_s = hash_len(x, TABLE_BITS, HASH_SHORT_BYTES)
        let prev_hash_l = hash_len(x, TABLE_BITS, HASH_LONG_BYTES)
        e.table[prev_hash_s] = TableEntry { offset: o }
        let mutable e_long = &e.b_table[prev_hash_l]
        (e_long.cur, e_long.prev) = (TableEntry { offset: o }, e_long.cur)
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

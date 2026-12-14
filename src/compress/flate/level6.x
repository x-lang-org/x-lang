// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/level6.go
module flate

// Level 6 extends level 5, but does "repeat offset" check,
// as well as adding more hash entries to the tables.
struct FastEncL6 {
    fast_gen: FastGen,
    table: [TableEntry; TABLE_SIZE],
    b_table: [TableEntryPrev; TABLE_SIZE],
}

function (self_recv: &FastEncL6).add_block(src: [byte]) -> int32 {
    return self_recv.fast_gen.add_block(src)
}

function (self_recv: &FastEncL6).get_fast_gen() -> &FastGen {
    return self_recv.fast_gen.get_fast_gen()
}

function (self_recv: &FastEncL6).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_limited(s, t, src)
}

function (self_recv: &FastEncL6).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_long(s, t, src)
}

function (self_recv: &FastEncL6).reset() {
    self_recv.fast_gen.reset()
}

function (mutable e: &FastEncL6).encode(mutable dst: &Tokens, mutable src: [byte]) {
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
    let mutable repeat = 1 as int32
    loop {
        const SKIP_LOG = 7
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
                // Check repeat at s + repOff
                const REP_OFF = 1
                let mutable t2 = s - repeat + REP_OFF
                if load_le32(src, t2) == (cv >> (8 * REP_OFF)) as uint32 {
                    let ml = e.fast_gen.match_len_limited((s + 4 + REP_OFF) as integer, (t2 + 4) as integer, src) + 4
                    if ml > l {
                        t = t2
                        l = ml
                        s += REP_OFF
                        break
                    }
                }
                t2 = l_candidate.cur.offset - e.fast_gen.cur
                if next_s - t2 < MAX_MATCH_OFFSET {
                    if load_le32(src, t2) == next as uint32 {
                        let ml = e.fast_gen.match_len_limited((next_s + 4) as integer, (t2 + 4) as integer, src) + 4
                        if ml > l {
                            t = t2
                            s = next_s
                            l = ml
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
            if s_at < s_limit {
                // Allow some bytes at the beginning to mismatch.
                // Sweet spot is 2/3 bytes depending on input.
                // 3 is only a little better when it is but sometimes a lot worse.
                // The skipped bytes are tested in extend backwards,
                // and still picked up as part of the match if they do.
                const SKIP_BEGINNING = 2
                let e_long = &e.b_table[hash_len(load_le64(src, s_at), TABLE_BITS, HASH_LONG_BYTES)]
                let mutable t2 = e_long.cur.offset - e.fast_gen.cur - l + SKIP_BEGINNING
                let s2 = s + SKIP_BEGINNING
                let off = s2 - t2
                if off < MAX_MATCH_OFFSET {
                    if off > 0 and t2 >= 0 {
                        {
                            let l2 = e.fast_gen.match_len_long(s2 as integer, t2 as integer, src)
                            if l2 > l {
                                t = t2
                                l = l2
                                s = s2
                            }
                        }
                    }
                    t2 = e_long.prev.offset - e.fast_gen.cur - l + SKIP_BEGINNING
                    let off = s2 - t2
                    if off > 0 and off < MAX_MATCH_OFFSET and t2 >= 0 {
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
        repeat = s - t
        s += l
        next_emit = s
        if next_s >= s {
            s = next_s + 1
        }
        if s >= s_limit {
            {
                let mutable i = next_s + 1
                while i < (src.length() as int32) - 8 {
                    let cv = load_le64(src, i)
                    e.table[hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)] = TableEntry { offset: i + e.fast_gen.cur }
                    let mutable e_long = &e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)]
                    (e_long.cur, e_long.prev) = (TableEntry { offset: i + e.fast_gen.cur }, e_long.cur)
                    i += 2
                }
            }
            jump 'emit_remainder
        }
        {
            let mutable i = next_s + 1
            while i < s - 1 {
                let cv = load_le64(src, i)
                let t = TableEntry { offset: i + e.fast_gen.cur }
                let t2 = TableEntry { offset: t.offset + 1 }
                let mutable e_long = &e.b_table[hash_len(cv, TABLE_BITS, HASH_LONG_BYTES)]
                let mutable e_long2 = &e.b_table[hash_len(cv >> 8, TABLE_BITS, HASH_LONG_BYTES)]
                e.table[hash_len(cv, TABLE_BITS, HASH_SHORT_BYTES)] = t
                (e_long.cur, e_long.prev) = (t, e_long.cur)
                (e_long2.cur, e_long2.prev) = (t2, e_long2.cur)
                i += 2
            }
        }
        cv = load_le64(src, s)
    }
    label 'emit_remainder:
    if next_emit as integer < src.length() {
        if dst.n == 0 {
            return
        }
        emit_literals(dst, src[next_emit..])
    }
}

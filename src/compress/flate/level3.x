// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/level3.go
module flate

const L3_TABLE_BITS = 16

const L3_TABLE_SIZE = 1 << L3_TABLE_BITS

// Level 3 uses a similar algorithm to level 2, with a smaller table,
// but will check up two candidates for each iteration with more
// entries added to the table.
struct FastEncL3 {
    fast_gen: FastGen,
    table: [TableEntryPrev; L3_TABLE_SIZE],
}

function (self_recv: &FastEncL3).add_block(src: [byte]) -> int32 {
    return self_recv.fast_gen.add_block(src)
}

function (self_recv: &FastEncL3).get_fast_gen() -> &FastGen {
    return self_recv.fast_gen.get_fast_gen()
}

function (self_recv: &FastEncL3).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_limited(s, t, src)
}

function (self_recv: &FastEncL3).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_long(s, t, src)
}

function (self_recv: &FastEncL3).reset() {
    self_recv.fast_gen.reset()
}

function (mutable e: &FastEncL3).encode(mutable dst: &Tokens, mutable src: [byte]) {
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
            let mutable v = e.table[i]
            if v.cur.offset <= min_off {
                v.cur.offset = 0
            } else {
                v.cur.offset = v.cur.offset - e.fast_gen.cur + MAX_MATCH_OFFSET
            }
            if v.prev.offset <= min_off {
                v.prev.offset = 0
            } else {
                v.prev.offset = v.prev.offset - e.fast_gen.cur + MAX_MATCH_OFFSET
            }
            e.table[i] = v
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
        const SKIP_LOG = 7
        let mutable next_s = s
        let mutable candidate = TableEntry {}
        loop {
            let next_hash = hash_len(cv, L3_TABLE_BITS, HASH_BYTES)
            s = next_s
            next_s = s + 1 + ((s - next_emit) >> SKIP_LOG)
            if next_s > s_limit {
                jump 'emit_remainder
            }
            let candidates = e.table[next_hash]
            let now = load_le64(src, next_s)
            let min_offset = e.fast_gen.cur + s - (MAX_MATCH_OFFSET - 4)
            e.table[next_hash] = TableEntryPrev { prev: candidates.cur, cur: TableEntry { offset: s + e.fast_gen.cur } }
            candidate = candidates.cur
            if candidate.offset < min_offset {
                cv = now
                continue
            }
            if cv as uint32 == load_le32(src, candidate.offset - e.fast_gen.cur) {
                if candidates.prev.offset < min_offset or cv as uint32 != load_le32(src, candidates.prev.offset - e.fast_gen.cur) {
                    break
                }
                let offset = s - (candidate.offset - e.fast_gen.cur)
                let o2 = s - (candidates.prev.offset - e.fast_gen.cur)
                let l1 = match_len(src[s + 4..], src[s - offset + 4..])
                let l2 = match_len(src[s + 4..], src[s - o2 + 4..])
                if l2 > l1 {
                    candidate = candidates.prev
                }
                break
            } else {
                candidate = candidates.prev
                if candidate.offset > min_offset and cv as uint32 == load_le32(src, candidate.offset - e.fast_gen.cur) {
                    break
                }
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
                t += l
                if (t + 8) as integer < src.length() and t > 0 {
                    cv = load_le64(src, t)
                    let next_hash = hash_len(cv, L3_TABLE_BITS, HASH_BYTES)
                    e.table[next_hash] = TableEntryPrev { prev: e.table[next_hash].cur, cur: TableEntry { offset: e.fast_gen.cur + t } }
                }
                jump 'emit_remainder
            }
            {
                let mutable i = s - l + 2
                while i < s - 5 {
                    let next_hash = hash_len(load_le64(src, i), L3_TABLE_BITS, HASH_BYTES)
                    e.table[next_hash] = TableEntryPrev { prev: e.table[next_hash].cur, cur: TableEntry { offset: e.fast_gen.cur + i } }
                    i += 6
                }
            }
            let mutable x = load_le64(src, s - 2)
            let mutable prev_hash = hash_len(x, L3_TABLE_BITS, HASH_BYTES)
            e.table[prev_hash] = TableEntryPrev { prev: e.table[prev_hash].cur, cur: TableEntry { offset: e.fast_gen.cur + s - 2 } }
            x >>= 8
            prev_hash = hash_len(x, L3_TABLE_BITS, HASH_BYTES)
            e.table[prev_hash] = TableEntryPrev { prev: e.table[prev_hash].cur, cur: TableEntry { offset: e.fast_gen.cur + s - 1 } }
            x >>= 8
            let curr_hash = hash_len(x, L3_TABLE_BITS, HASH_BYTES)
            let candidates = e.table[curr_hash]
            cv = x
            e.table[curr_hash] = TableEntryPrev { prev: candidates.cur, cur: TableEntry { offset: s + e.fast_gen.cur } }
            candidate = candidates.cur
            let min_offset = e.fast_gen.cur + s - (MAX_MATCH_OFFSET - 4)
            if candidate.offset > min_offset {
                if cv as uint32 == load_le32(src, candidate.offset - e.fast_gen.cur) {
                    continue
                }
                candidate = candidates.prev
                if candidate.offset > min_offset and cv as uint32 == load_le32(src, candidate.offset - e.fast_gen.cur) {
                    continue
                }
            }
            cv = x >> 8
            s += 1
            break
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

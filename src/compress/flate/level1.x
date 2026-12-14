// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/level1.go
module flate

// Level 1 uses a single small table with 5 byte hashes.
struct FastEncL1 {
    fast_gen: FastGen,
    table: [TableEntry; TABLE_SIZE],
}

function (self_recv: &FastEncL1).add_block(src: [byte]) -> int32 {
    return self_recv.fast_gen.add_block(src)
}

function (self_recv: &FastEncL1).get_fast_gen() -> &FastGen {
    return self_recv.fast_gen.get_fast_gen()
}

function (self_recv: &FastEncL1).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_limited(s, t, src)
}

function (self_recv: &FastEncL1).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return self_recv.fast_gen.match_len_long(s, t, src)
}

function (self_recv: &FastEncL1).reset() {
    self_recv.fast_gen.reset()
}

function (mutable e: &FastEncL1).encode(mutable dst: &Tokens, mutable src: [byte]) {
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
        const SKIP_LOG = 5
        const DO_EVERY = 2
        let mutable next_s = s
        let mutable candidate = TableEntry {}
        let mutable t: int32 = 0
        loop {
            let mutable next_hash = hash_len(cv, TABLE_BITS, HASH_BYTES)
            candidate = e.table[next_hash]
            next_s = s + DO_EVERY + ((s - next_emit) >> SKIP_LOG)
            if next_s > s_limit {
                jump 'emit_remainder
            }
            let mutable now = load_le64(src, next_s)
            e.table[next_hash] = TableEntry { offset: s + e.fast_gen.cur }
            next_hash = hash_len(now, TABLE_BITS, HASH_BYTES)
            t = candidate.offset - e.fast_gen.cur
            if s - t < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t) {
                e.table[next_hash] = TableEntry { offset: next_s + e.fast_gen.cur }
                break
            }
            cv = now
            s = next_s
            next_s += 1
            candidate = e.table[next_hash]
            now >>= 8
            e.table[next_hash] = TableEntry { offset: s + e.fast_gen.cur }
            t = candidate.offset - e.fast_gen.cur
            if s - t < MAX_MATCH_OFFSET and cv as uint32 == load_le32(src, t) {
                e.table[next_hash] = TableEntry { offset: next_s + e.fast_gen.cur }
                break
            }
            cv = now
            s = next_s
        }
        loop {
            let mutable l = e.fast_gen.match_len_long((s + 4) as integer, (t + 4) as integer, src) + 4
            while t > 0 and s > next_emit and load_le8(src, t - 1) == load_le8(src, s - 1) {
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
            let mutable x_offset = (s - t - BASE_MATCH_OFFSET) as uint32
            let mutable x_length = l
            let oc = offset_code(x_offset)
            x_offset |= oc << 16
            while x_length > 0 {
                let mutable xl = x_length
                if xl > 258 {
                    if xl > 258 + BASE_MATCH_LENGTH {
                        xl = 258
                    } else {
                        xl = 258 - BASE_MATCH_LENGTH
                    }
                }
                x_length -= xl
                xl -= BASE_MATCH_LENGTH
                dst.extra_hist[length_codes1[xl as uint8]] += 1
                dst.off_hist[oc] += 1
                dst.tokens[dst.n] = (MATCH_TYPE | ((xl as uint32) << LENGTH_SHIFT) | x_offset) as Token
                dst.n += 1
            }
            s += l
            next_emit = s
            if next_s >= s {
                s = next_s + 1
            }
            if s >= s_limit {
                if (s + l + 8) as integer < src.length() {
                    let cv = load_le64(src, s)
                    e.table[hash_len(cv, TABLE_BITS, HASH_BYTES)] = TableEntry { offset: s + e.fast_gen.cur }
                }
                jump 'emit_remainder
            }
            let mutable x = load_le64(src, s - 2)
            let o = e.fast_gen.cur + s - 2
            let prev_hash = hash_len(x, TABLE_BITS, HASH_BYTES)
            e.table[prev_hash] = TableEntry { offset: o }
            x >>= 16
            let curr_hash = hash_len(x, TABLE_BITS, HASH_BYTES)
            candidate = e.table[curr_hash]
            e.table[curr_hash] = TableEntry { offset: o + 2 }
            t = candidate.offset - e.fast_gen.cur
            if s - t > MAX_MATCH_OFFSET or x as uint32 != load_le32(src, t) {
                cv = x >> 8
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

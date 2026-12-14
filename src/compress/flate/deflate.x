// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/deflate.go
module flate

import errors
import fmt
import io
import math
import slices

export const NO_COMPRESSION = 0

export const BEST_SPEED = 1

export const BEST_COMPRESSION = 9

export const DEFAULT_COMPRESSION = -1

// HUFFMAN_ONLY disables Lempel-Ziv match searching and only performs Huffman
// entropy encoding. This mode is useful in compressing data that has
// already been compressed with an LZ style algorithm (e.g. Snappy or LZ4)
// that lacks an entropy encoder. Compression gains are achieved when
// certain bytes in the input stream occur more frequently than others.
// Note that HuffmanOnly produces a compressed output that is
// RFC 1951 compliant. That is, any valid DEFLATE decompressor will
// continue to be able to decompress this output.
export const HUFFMAN_ONLY = -2

const LOG_WINDOW_SIZE = 15

const WINDOW_SIZE = 1 << LOG_WINDOW_SIZE

const WINDOW_MASK = WINDOW_SIZE - 1

const MIN_MATCH_LENGTH = 4

const MAX_MATCH_LENGTH = 258

const MIN_OFFSET_SIZE = 1

// The maximum number of tokens we will encode at the time.
// Smaller sizes usually creates less optimal blocks.
// Bigger can make context switching slow.
// We use this for levels 7-9, so we make it big.
const MAX_FLATE_BLOCK_TOKENS = 1 << 15

const MAX_STORE_BLOCK_SIZE = 65535

const HASH_BITS = 17

const HASH_SIZE = 1 << HASH_BITS

const HASH_MASK = (1 << HASH_BITS) - 1

const MAX_HASH_OFFSET = 1 << 28

const SKIP_NEVER = math::MAX_INT32

// CompressionLevel holds the parameters for levels 7-9.
struct CompressionLevel {
    good: int32,
    lazy: int32,
    nice: int32,
    chain: int32,
    level: integer,
}

let levels: [CompressionLevel] = [
    CompressionLevel {}, CompressionLevel { good: 0, lazy: 0, nice: 0, chain: 0, level: 1 },
    CompressionLevel { good: 0, lazy: 0, nice: 0, chain: 0, level: 2 },
    CompressionLevel { good: 0, lazy: 0, nice: 0, chain: 0, level: 3 },
    CompressionLevel { good: 0, lazy: 0, nice: 0, chain: 0, level: 4 },
    CompressionLevel { good: 0, lazy: 0, nice: 0, chain: 0, level: 5 },
    CompressionLevel { good: 0, lazy: 0, nice: 0, chain: 0, level: 6 },
    CompressionLevel { good: 8, lazy: 12, nice: 16, chain: 24, level: 7 },
    CompressionLevel { good: 16, lazy: 30, nice: 40, chain: 64, level: 8 },
    CompressionLevel { good: 32, lazy: 258, nice: 258, chain: 1024, level: 9 }
]

// AdvancedState contains state for levels 7-9, with bigger hash tables, etc.
struct AdvancedState {
    length: int32,
    offset: int32,
    max_insert_index: int32,
    chain_head: int32,
    hash_offset: int32,
    literal_counter: uint16,
    index: int32,
    hash_match: [uint32; MAX_MATCH_LENGTH + MIN_MATCH_LENGTH],
    hash_head: [int32; HASH_SIZE],
    hash_prev: [int32; WINDOW_SIZE],
}

struct Compressor {
    compression_level: CompressionLevel,
    h: &HuffmanEncoder,
    w: &HuffmanBitWriter,
    fill: (&Compressor, [byte]) -> integer,
    step: (&Compressor) -> unit,
    window: [byte],
    window_end: int32,
    block_start: int32,
    err: Error,
    tokens: Tokens,
    fast: FastEnc,
    state: &AdvancedState,
    sync: boolean,
    byte_available: boolean,
}

// Compressor.fill_deflate will add b to the current window for levels 7-9.
function (mutable d: &Compressor).fill_deflate(b: [byte]) -> integer {
    let mutable s = d.state
    if s.index >= 2 * WINDOW_SIZE - (MIN_MATCH_LENGTH + MAX_MATCH_LENGTH) {
        d.window[..].copy_from(d.window[WINDOW_SIZE..<2 * WINDOW_SIZE])
        s.index -= WINDOW_SIZE
        d.window_end -= WINDOW_SIZE
        if d.block_start >= WINDOW_SIZE {
            d.block_start -= WINDOW_SIZE
        } else {
            d.block_start = math::MAX_INT32
        }
        s.hash_offset += WINDOW_SIZE
        if s.hash_offset > MAX_HASH_OFFSET {
            let delta = s.hash_offset - 1
            s.hash_offset -= delta
            s.chain_head -= delta
            for (i, v) in &s.hash_prev {
                s.hash_prev[i] = max(v - delta, 0)
            }
            for (i, v) in &s.hash_head {
                s.hash_head[i] = max(v - delta, 0)
            }
        }
    }
    let n = d.window[d.window_end..].copy_from(b)
    d.window_end += n as int32
    return n
}

// Compressor.write_block will write tokens to output.
// The provided index is where the block starts in d.window.
function (mutable d: &Compressor).write_block(tok: &Tokens, index: int32, eof: boolean) -> Error {
    if index > 0 or eof {
        let mutable window: [byte] = nil
        if d.block_start <= index {
            window = d.window[d.block_start..<index]
        }
        d.block_start = index
        d.w.write_block_dynamic(tok, eof, window, d.sync)
        return d.w.err
    }
    return nil
}

// Compressor.write_block_skip writes the current block and uses the number of tokens
// to determine if the block should be stored when there are no matches, or
// only Huffman encoded.
function (mutable d: &Compressor).write_block_skip(tok: &Tokens, index: int32, eof: boolean) -> Error {
    if index > 0 or eof {
        if d.block_start <= index {
            let window = d.window[d.block_start..<index]
            if tok.n as integer > window.length() - (window.length() >> 6) {
                d.w.write_block_huff(eof, window, d.sync)
            } else {
                d.w.write_block_dynamic(tok, eof, window, d.sync)
            }
        } else {
            d.w.write_block(tok, eof, nil)
        }
        d.block_start = index
        return d.w.err
    }
    return nil
}

// Compressor.fill_window will fill the current window with the supplied
// dictionary and calculate all hashes.
// This is much faster than doing a full encode.
// Should only be used after a start/reset.
function (mutable d: &Compressor).fill_window(mutable b: [byte]) {
    if d.compression_level.level <= 0 {
        return
    }
    if d.fast != nil {
        if b.length() > MAX_MATCH_OFFSET {
            b = b[b.length() - MAX_MATCH_OFFSET..]
        }
        d.fast.encode(&d.tokens, b)
        d.tokens.reset()
        return
    }
    let mutable s = d.state
    if b.length() > WINDOW_SIZE {
        b = b[b.length() - WINDOW_SIZE..]
    }
    let n = d.window[d.window_end..].copy_from(b) as int32
    let loops = (n + 256 - MIN_MATCH_LENGTH) / 256
    {
        let mutable j: int32 = 0
        while j < loops {
            let startindex = j * 256
            let end = min(startindex + 256 + MIN_MATCH_LENGTH - 1, n)
            let tocheck = d.window[startindex..<end]
            let dst_size = tocheck.length() - MIN_MATCH_LENGTH + 1
            if dst_size <= 0 {
                j += 1
                continue
            }
            let dst = s.hash_match[..<dst_size]
            bulk_hash4(tocheck, dst)
            let mutable new_h: uint32 = 0
            for (i, val) in dst {
                let di = (i as int32) + startindex
                new_h = val & HASH_MASK
                s.hash_prev[di & WINDOW_MASK] = s.hash_head[new_h]
                s.hash_head[new_h] = di + s.hash_offset
            }
            j += 1
        }
    }
    d.window_end += n
    s.index = n
    d.block_start = d.window_end
}

// Compressor.find_match finds the longest match starting at pos in the hash chain starting
// at prevHead. It searches up to d.chain entries in the chain.
function (mutable d: &Compressor).find_match(pos: int32, prev_head: int32, lookahead: int32) -> (int32, int32, boolean) {
    let mutable length: int32 = 0
    let mutable offset: int32 = 0
    let mutable ok: boolean = false
    let min_match_look = min(lookahead, MAX_MATCH_LENGTH)
    let win = d.window[0..<pos + min_match_look]
    let nice = min(d.compression_level.nice, (win.length() as int32) - pos)
    let mutable tries = d.compression_level.chain
    length = MIN_MATCH_LENGTH - 1
    let mutable w_end = win[pos + length]
    let w_pos = win[pos..]
    let min_index = max(pos - WINDOW_SIZE, 0)
    offset = 0
    let mutable c_gain = 4
    // Some like it higher (CSV), some like it lower (JSON)
    const BASE_COST = 3
    {
        let mutable i = prev_head
        while tries > 0 {
            if w_end == win[i + length] {
                let n = match_len(win[i..<i + min_match_look], w_pos) as int32
                if n > length {
                    if d.compression_level.chain >= 100 {
                        let new_gain = d.h.bit_length_raw(w_pos[..<n]) - (offset_extra_bits[offset_code((pos - i) as uint32)] as integer) - BASE_COST - (length_extra_bits[length_codes[(n - 3) & 255]] as integer)
                        if new_gain <= c_gain {
                            jump 'next
                        }
                        c_gain = new_gain
                    }
                    length = n
                    offset = pos - i
                    ok = true
                    if n >= nice {
                        break
                    }
                    w_end = win[pos + n]
                }
            }
            label 'next:
            if i <= min_index {
                break
            }
            i = d.state.hash_prev[i & WINDOW_MASK] - d.state.hash_offset
            if i < min_index {
                break
            }
            tries -= 1
        }
    }
    return (length, offset, ok)
}

// Compressor.write_stored_block writes an uncompressed block to the stream.
function (mutable d: &Compressor).write_stored_block(buf: [byte]) -> Error {
    {
        d.w.write_stored_header(buf.length(), false)
        if d.w.err != nil {
            return d.w.err
        }
    }
    d.w.write_bytes(buf)
    return d.w.err
}

// hash4 returns a hash representation of the first 4 bytes
// of the supplied slice.
// The caller must ensure that b.length() >= 4.
function hash4(b: [byte]) -> uint32 {
    return hash4u(load_le32(b, 0), HASH_BITS)
}

// hash4 returns the hash of u to fit in a hash table with h bits.
// Preferably h should be a constant and should always be <32.
function hash4u(u: uint32, h: uint8) -> uint32 {
    return (u * PRIME4BYTES) >> (32 - h)
}

// bulk_hash4 sets dst[i] = hash4(b[i:i+4]) for all i <= b.length()-4.
function bulk_hash4(b: [byte], mutable dst: [uint32]) {
    if b.length() < 4 {
        return
    }
    let mutable hb = load_le32(b, 0)
    dst[0] = hash4u(hb, HASH_BITS)
    let end = b.length() - 4 + 1
    {
        let mutable i = 1
        while i < end {
            hb = (hb >> 8) | ((b[i + 3] as uint32) << 24)
            dst[i] = hash4u(hb, HASH_BITS)
            i += 1
        }
    }
}

// Compressor.init_deflate initializes d for levels 7-9.
function (mutable d: &Compressor).init_deflate() {
    d.window = ([byte])::with_length(2 * WINDOW_SIZE)
    d.byte_available = false
    d.err = nil
    if d.state == nil {
        return
    }
    let mutable s = d.state
    s.index = 0
    s.hash_offset = 1
    s.length = MIN_MATCH_LENGTH - 1
    s.offset = 0
    s.chain_head = -1
}

// Compressor.try_better_match_at_end checks whether a better match exists at the end of the
// previous match and, if so, emits the skipped literals and adjusts the match.
// Returns the (possibly updated) prevLength and prevOffset.
function (mutable d: &Compressor).try_better_match_at_end(mutable prev_length: int32, mutable prev_offset: int32, lookahead: int32) -> (int32, int32) {
    // We start checking at checkOff from the current match position.
    // This allows up to two additional literals, but that could be
    // compensated by a higher quality match.
    // If the match looks better, we extend backwards.
    const CHECK_OFF = 2
    let mutable s = d.state
    if prev_length >= MAX_MATCH_LENGTH - CHECK_OFF {
        return (prev_length, prev_offset)
    }
    let prev_index = s.index - 1
    if prev_index + prev_length >= s.max_insert_index {
        return (prev_length, prev_offset)
    }
    let end = min(lookahead, MAX_MATCH_LENGTH + CHECK_OFF) + prev_index
    let min_index = max(s.index - WINDOW_SIZE, 0)
    let h = hash4(d.window[prev_index + prev_length..])
    let ch2 = s.hash_head[h] - s.hash_offset - prev_length
    if prev_index - ch2 == prev_offset or ch2 <= min_index + CHECK_OFF {
        return (prev_length, prev_offset)
    }
    let length = match_len(d.window[prev_index + CHECK_OFF..<end], d.window[ch2 + CHECK_OFF..]) as int32
    if length <= prev_length {
        return (prev_length, prev_offset)
    }
    prev_length = length
    prev_offset = prev_index - ch2
    {
        let mutable i = (CHECK_OFF - 1) as int32
        while i >= 0 {
            if prev_length >= MAX_MATCH_LENGTH or d.window[prev_index + i] != d.window[ch2 + i] {
                {
                    let mutable j: int32 = 0
                    while j < i + 1 {
                        d.tokens.add_literal(d.window[prev_index + j])
                        if d.tokens.n == MAX_FLATE_BLOCK_TOKENS {
                            {
                                d.err = d.write_block(&d.tokens, s.index, false)
                                if d.err != nil {
                                    return (prev_length, prev_offset)
                                }
                            }
                            d.tokens.reset()
                        }
                        s.index += 1
                        if s.index < s.max_insert_index {
                            let h = hash4(d.window[s.index..])
                            let ch = s.hash_head[h]
                            s.chain_head = ch
                            s.hash_prev[s.index & WINDOW_MASK] = ch
                            s.hash_head[h] = s.index + s.hash_offset
                        }
                        j += 1
                    }
                }
                break
            }
            prev_length += 1
            i -= 1
        }
    }
    return (prev_length, prev_offset)
}

// Compressor.skip_literals emits extra literal bytes during long runs of incompressible data,
// skipping ahead to avoid futile match searches. Returns false on write error.
function (mutable d: &Compressor).skip_literals() -> boolean {
    let mutable s = d.state
    let mutable n = (s.literal_counter as int32) - d.compression_level.chain
    if n <= 0 {
        return true
    }
    n = 1 + (n >> 6)
    for _ in 0..<n {
        if s.index >= d.window_end - 1 {
            break
        }
        d.tokens.add_literal(d.window[s.index - 1])
        if d.tokens.n == MAX_FLATE_BLOCK_TOKENS {
            {
                d.err = d.write_block(&d.tokens, s.index, false)
                if d.err != nil {
                    return false
                }
            }
            d.tokens.reset()
        }
        if s.index < s.max_insert_index {
            let h = hash4(d.window[s.index..])
            let ch = s.hash_head[h]
            s.chain_head = ch
            s.hash_prev[s.index & WINDOW_MASK] = ch
            s.hash_head[h] = s.index + s.hash_offset
        }
        s.index += 1
    }
    d.tokens.add_literal(d.window[s.index - 1])
    d.byte_available = false
    if d.tokens.n == MAX_FLATE_BLOCK_TOKENS {
        {
            d.err = d.write_block(&d.tokens, s.index, false)
            if d.err != nil {
                return false
            }
        }
        d.tokens.reset()
    }
    return true
}

// Compressor.deflate_lazy encodes the current window using lazy matching.
// Lazy matching defers emitting a match to see if the next position yields a better one.
// Unique to levels 7-9 is that more than 2 matches are potentially checked
// until a good/nice one is found.
function (mutable d: &Compressor).deflate_lazy() {
    let mutable s = d.state
    if d.window_end - s.index < MIN_MATCH_LENGTH + MAX_MATCH_LENGTH and not d.sync {
        return
    }
    if d.window_end != s.index and d.compression_level.chain > 100 {
        if d.h == nil {
            d.h = new_huffman_encoder(MAX_FLATE_BLOCK_TOKENS)
        }
        let mutable tmp: [uint16; 256] = ([uint16; 256])::zero()
        let mutable to_index = d.window[s.index..<d.window_end]
        to_index = to_index[..<min(to_index.length(), MAX_FLATE_BLOCK_TOKENS)]
        for v in to_index {
            tmp[v] += 1
        }
        d.h.generate(tmp[..], 15)
    }
    s.max_insert_index = d.window_end - (MIN_MATCH_LENGTH - 1)
    loop {
        let lookahead = d.window_end - s.index
        if lookahead < MIN_MATCH_LENGTH + MAX_MATCH_LENGTH {
            if not d.sync {
                return
            }
            if lookahead == 0 {
                if d.byte_available {
                    d.tokens.add_literal(d.window[s.index - 1])
                    d.byte_available = false
                }
                if d.tokens.n > 0 {
                    {
                        d.err = d.write_block(&d.tokens, s.index, false)
                        if d.err != nil {
                            return
                        }
                    }
                    d.tokens.reset()
                }
                return
            }
        }
        if s.index < s.max_insert_index {
            let h = hash4(d.window[s.index..])
            let ch = s.hash_head[h]
            s.chain_head = ch
            s.hash_prev[s.index & WINDOW_MASK] = ch
            s.hash_head[h] = s.index + s.hash_offset
        }
        let mutable prev_length = s.length
        let mutable prev_offset = s.offset
        s.length = MIN_MATCH_LENGTH - 1
        s.offset = 0
        let min_index = max(s.index - WINDOW_SIZE, 0)
        if s.chain_head - s.hash_offset >= min_index and lookahead > prev_length and prev_length < d.compression_level.lazy {
            {
                let (new_length, new_offset, ok) = d.find_match(s.index, s.chain_head - s.hash_offset, lookahead)
                if ok {
                    s.length = new_length
                    s.offset = new_offset
                }
            }
        }
        if prev_length >= MIN_MATCH_LENGTH and s.length <= prev_length {
            (prev_length, prev_offset) = d.try_better_match_at_end(prev_length, prev_offset, lookahead)
            if d.err != nil {
                return
            }
            d.tokens.add_match((prev_length - 3) as uint32, (prev_offset - MIN_OFFSET_SIZE) as uint32)
            let new_index = s.index + prev_length - 1
            let mutable end = min(new_index, s.max_insert_index)
            end += MIN_MATCH_LENGTH - 1
            let startindex = min(s.index + 1, s.max_insert_index)
            let tocheck = d.window[startindex..<end]
            let dst_size = tocheck.length() - MIN_MATCH_LENGTH + 1
            if dst_size > 0 {
                let dst = s.hash_match[..<dst_size]
                bulk_hash4(tocheck, dst)
                let mutable new_h: uint32 = 0
                for (i, val) in dst {
                    let di = (i as int32) + startindex
                    new_h = val & HASH_MASK
                    s.hash_prev[di & WINDOW_MASK] = s.hash_head[new_h]
                    s.hash_head[new_h] = di + s.hash_offset
                }
            }
            s.index = new_index
            d.byte_available = false
            s.length = MIN_MATCH_LENGTH - 1
            if d.tokens.n == MAX_FLATE_BLOCK_TOKENS {
                {
                    d.err = d.write_block(&d.tokens, s.index, false)
                    if d.err != nil {
                        return
                    }
                }
                d.tokens.reset()
            }
            s.literal_counter = 0
            continue
        }
        if s.length >= MIN_MATCH_LENGTH {
            s.literal_counter = 0
        }
        if d.byte_available {
            s.literal_counter += 1
            d.tokens.add_literal(d.window[s.index - 1])
            if d.tokens.n == MAX_FLATE_BLOCK_TOKENS {
                {
                    d.err = d.write_block(&d.tokens, s.index, false)
                    if d.err != nil {
                        return
                    }
                }
                d.tokens.reset()
            }
            s.index += 1
            if not d.skip_literals() {
                return
            }
        } else {
            s.index += 1
            d.byte_available = true
        }
    }
}

// Compressor.store will store the current window if it has filled or if we are in sync.
function (mutable d: &Compressor).store() {
    if d.window_end > 0 and (d.window_end == MAX_STORE_BLOCK_SIZE or d.sync) {
        d.err = d.write_stored_block(d.window[..<d.window_end])
        d.window_end = 0
    }
}

// Compressor.fill_block appends b to d.window, returning the number of bytes copied.
// If n < b.length(), the window is filled.
function (mutable d: &Compressor).fill_block(b: [byte]) -> integer {
    let n = d.window[d.window_end..].copy_from(b)
    d.window_end += n as int32
    return n
}

// Compressor.deflate_huff compresses and stores the current window
// (if it has filled or if we are in sync or flush).
// It uses Huffman-only encoding.
function (mutable d: &Compressor).deflate_huff() {
    if (d.window_end as integer < d.window.length() and not d.sync) or d.window_end == 0 {
        return
    }
    d.w.write_block_huff(false, d.window[..<d.window_end], d.sync)
    d.err = d.w.err
    d.window_end = 0
}

// Compressor.deflate_fast encodes the current window
// if it has filled or if we are doing sync/flush.
// It uses the level 1-6 fast encoding.
function (mutable d: &Compressor).deflate_fast() {
    if d.window_end as integer < d.window.length() {
        if not d.sync {
            return
        }
        if d.window_end < 128 {
            if d.window_end == 0 {
                return
            }
            if d.window_end <= 32 {
                d.err = d.write_stored_block(d.window[..<d.window_end])
            } else {
                d.w.write_block_huff(false, d.window[..<d.window_end], true)
                d.err = d.w.err
            }
            d.tokens.reset()
            d.window_end = 0
            d.fast.reset()
            return
        }
    }
    d.fast.encode(&d.tokens, d.window[..<d.window_end])
    if d.tokens.n == 0 {
        d.err = d.write_stored_block(d.window[..<d.window_end])
    } else if d.tokens.n as int32 > d.window_end - (d.window_end >> 4) {
        d.w.write_block_huff(false, d.window[..<d.window_end], d.sync)
        d.err = d.w.err
    } else {
        d.w.write_block_dynamic(&d.tokens, false, d.window[..<d.window_end], d.sync)
        d.err = d.w.err
    }
    d.tokens.reset()
    d.window_end = 0
}

// Compressor.write adds b to the compressor.
// It can only return a short length if an error occurs.
function (d: &Compressor).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if d.err != nil {
        return (0, d.err)
    }
    n = b.length()
    while b.length() > 0 {
        if d.window_end as integer == d.window.length() or d.sync {
            d.step(d)
        }
        b = b[d.fill(d, b)..]
        if d.err != nil {
            return (0, d.err)
        }
    }
    return (n, d.err)
}

// Compressor.sync_flush will flush the compressor by writing
// any remaining window and writing a stored block
// to byte-align the output.
function (mutable d: &Compressor).sync_flush() -> Error {
    if d.err != nil {
        return d.err
    }
    d.sync = true
    d.step(d)
    if d.err == nil {
        d.w.write_stored_header(0, false)
        d.w.flush()
        d.err = d.w.err
    }
    d.sync = false
    return d.err
}

// Compressor.init a new encode with new writer and compression level.
function (mutable d: &Compressor).init(w: io::Writer, mutable level: integer) -> Error {
    d.w = new_huffman_bit_writer(w)
    when {
        level == NO_COMPRESSION => {
            d.window = ([byte])::with_length(MAX_STORE_BLOCK_SIZE)
            d.fill = (&Compressor)::fill_block
            d.step = (&Compressor)::store
        }
        level == HUFFMAN_ONLY => {
            d.w.log_new_table_penalty = 10
            d.window = ([byte])::with_length(32 << 10)
            d.fill = (&Compressor)::fill_block
            d.step = (&Compressor)::deflate_huff
        }
        level == DEFAULT_COMPRESSION => {
            level = 6
            {
                d.w.log_new_table_penalty = 7
                d.fast = new_fast_enc(level)
                d.window = ([byte])::with_length(MAX_STORE_BLOCK_SIZE)
                d.fill = (&Compressor)::fill_block
                d.step = (&Compressor)::deflate_fast
            }
        }
        1 <= level and level <= 6 => {
            d.w.log_new_table_penalty = 7
            d.fast = new_fast_enc(level)
            d.window = ([byte])::with_length(MAX_STORE_BLOCK_SIZE)
            d.fill = (&Compressor)::fill_block
            d.step = (&Compressor)::deflate_fast
        }
        7 <= level and level <= 9 => {
            d.w.log_new_table_penalty = 8
            d.state = &AdvancedState {}
            d.compression_level = levels[level]
            d.init_deflate()
            d.fill = (&Compressor)::fill_deflate
            d.step = (&Compressor)::deflate_lazy
        }
        _ => {
            return fmt::errorf("flate: invalid compression level %d: want value in range [-2, 9]", level)
        }
    }
    d.compression_level.level = level
    return nil
}

// Compressor.reset resets the compressor with a new output writer.
function (mutable d: &Compressor).reset(w: io::Writer) {
    d.w.reset(w)
    d.sync = false
    d.err = nil
    d.window_end = 0
    if d.fast != nil {
        d.fast.reset()
        d.tokens.reset()
        return
    }
    if d.compression_level.chain == 0 {
        return
    }
    let mutable s = d.state
    s.chain_head = -1
    s.hash_head[..].clear()
    s.hash_prev[..].clear()
    s.hash_offset = 1
    s.index = 0
    (d.block_start, d.byte_available) = (0, false)
    d.tokens.reset()
    s.length = MIN_MATCH_LENGTH - 1
    s.offset = 0
    s.literal_counter = 0
    s.max_insert_index = 0
}

let err_writer_closed = errors::new("flate: closed writer")

// Compressor.close flushes any uncompressed data and writes an EOF block.
function (mutable d: &Compressor).close() -> Error {
    if d.err == err_writer_closed {
        return nil
    }
    if d.err != nil {
        return d.err
    }
    d.sync = true
    d.step(d)
    if d.err != nil {
        return d.err
    }
    {
        d.w.write_stored_header(0, true)
        if d.w.err != nil {
            return d.w.err
        }
    }
    d.w.flush()
    if d.w.err != nil {
        return d.w.err
    }
    d.err = err_writer_closed
    d.w.reset(nil)
    return nil
}

// new_writer returns a new `Writer` compressing data at the given level.
// Following zlib, levels range from 1 (`BEST_SPEED`) to 9 (`BEST_COMPRESSION`);
// higher levels typically run slower but compress more. Level 0
// (`NO_COMPRESSION`) does not attempt any compression; it only adds the
// necessary DEFLATE framing.
// Level -1 (`DEFAULT_COMPRESSION`) uses the default compression level.
// Level -2 (`HUFFMAN_ONLY`) will use Huffman compression only, giving
// a very fast compression for all types of input, but sacrificing considerable
// compression efficiency.
// If level is in the range [-2, 9] then the error returned will be nil.
// Otherwise the error returned will be non-nil.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer(w: io::Writer, level: integer) -> (&Writer, Error) {
    let mutable dw = Writer {}
    {
        let err = dw.d.init(w, level)
        if err != nil {
            return (nil, err)
        }
    }
    return (&dw, nil)
}

// new_writer_dict is like `new_writer` but initializes the new
// `Writer` with a preset dictionary. The returned `Writer` behaves
// as if the dictionary had been written to it without producing
// any compressed output. The compressed data written to w
// can only be decompressed by a reader initialized with the
// same dictionary (see `new_reader_dict`).
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer_dict(w: io::Writer, level: integer, dict: [byte]) -> (&Writer, Error) {
    let (mutable zw, err) = new_writer(w, level)
    if err != nil {
        return (nil, err)
    }
    zw.d.fill_window(dict)
    zw.dict = slices::clone(dict)
    return (zw, err)
}

// A Writer takes data written to it and writes the compressed
// form of that data to an underlying writer (see `new_writer`).
export struct Writer {
    d: Compressor,
    dict: [byte],
}

// Writer.write writes data to w, which will eventually write the
// compressed form of data to its underlying writer.
export function (mutable w: &Writer).write(data: [byte]) -> (integer, Error) {
    return w.d.write(data)
}

// Writer.flush flushes any pending data to the underlying writer.
// It is useful mainly in compressed network protocols, to ensure that
// a remote reader has enough data to reconstruct a packet.
// Flush does not return until the data has been written.
// Calling Flush when there is no pending data still causes the `Writer`
// to emit a sync marker of at least 4 bytes.
// If the underlying writer returns an error, Flush returns that error.
// In the terminology of the zlib library, Flush is equivalent to Z_SYNC_FLUSH.
export function (mutable w: &Writer).flush() -> Error {
    return w.d.sync_flush()
}

// Writer.close flushes and closes the writer.
export function (mutable w: &Writer).close() -> Error {
    return w.d.close()
}

// Writer.reset discards the writer's state and makes it equivalent to
// the result of NewWriter or NewWriterDict called with dst
// and w's level and dictionary.
export function (mutable w: &Writer).reset(dst: io::Writer) {
    w.d.reset(dst)
    w.d.fill_window(w.dict)
}

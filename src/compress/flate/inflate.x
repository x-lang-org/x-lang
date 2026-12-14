// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package flate implements the DEFLATE compressed data format, described in
// RFC 1951.  The [compress/gzip] and [compress/zlib] packages implement access
// to DEFLATE-based file formats.

// Translated from go1.27.5 src/compress/flate/inflate.go
module flate

import bufio
import io
import math.bits
import strconv
import sync

const MAX_CODE_LEN = 16

// The next three numbers come from the RFC section 3.2.7, with the
// additional proviso in section 3.2.5 which implies that distance codes
// 30 and 31 should never occur in compressed data.
const MAX_NUM_LIT = 286

const MAX_NUM_DIST = 30

const NUM_CODES = 19

// Initialize the fixedHuffmanDecoder only once upon first use.
let mutable fixed_once: sync::Once

let mutable fixed_huffman_decoder: HuffmanDecoder

// A CorruptInputError reports the presence of corrupt input at a given offset.
export type CorruptInputError = int64

export function (e: CorruptInputError).error() -> string {
    return "flate: corrupt input before offset " + strconv::format_int(e as int64, 10)
}

// An InternalError reports an error in the flate code itself.
export type InternalError = string

export function (e: InternalError).error() -> string {
    return "flate: internal error: " + (e as string)
}

// A ReadError reports an error encountered while reading input.
// Deprecated: No longer returned.
export struct ReadError {
    export offset: int64,
    export err: Error,
}

export function (e: &ReadError).error() -> string {
    return "flate: read error at offset " + strconv::format_int(e.offset, 10) + ": " + e.err.error()
}

// A WriteError reports an error encountered while writing output.
// Deprecated: No longer returned.
export struct WriteError {
    export offset: int64,
    export err: Error,
}

export function (e: &WriteError).error() -> string {
    return "flate: write error at offset " + strconv::format_int(e.offset, 10) + ": " + e.err.error()
}

// Resetter resets a ReadCloser returned by `new_reader` or `new_reader_dict`
// to switch to a new underlying `Reader`. This permits reusing a ReadCloser
// instead of allocating a new one.
export interface Resetter {
    function reset(r: io::Reader, dict: [byte]) -> Error
}

const HUFFMAN_CHUNK_BITS = 9

const HUFFMAN_NUM_CHUNKS = 1 << HUFFMAN_CHUNK_BITS

const HUFFMAN_COUNT_MASK = 15

const HUFFMAN_VALUE_SHIFT = 4

struct HuffmanDecoder {
    min: integer,
    chunks: [uint32; HUFFMAN_NUM_CHUNKS],
    links: [[uint32]],
    link_mask: uint32,
}

// Initialize Huffman decoding tables from array of code lengths.
// Following this function, h is guaranteed to be initialized into a complete
// tree (i.e., neither over-subscribed nor under-subscribed). The exception is a
// degenerate case where the tree has only a single symbol with length 1. Empty
// trees are permitted.
function (mutable h: &HuffmanDecoder).init(lengths: [integer]) -> boolean {
    // Sanity enables additional runtime tests during Huffman
    // table construction. It's intended to be used during
    // development to supplement the currently ad-hoc unit tests.
    const SANITY = false
    if h.min != 0 {
        *h = HuffmanDecoder {}
    }
    let mutable count: [integer; MAX_CODE_LEN] = ([integer; 16])::zero()
    let mutable min: integer = 0
    let mutable max: integer = 0
    for n in lengths {
        if n == 0 {
            continue
        }
        if min == 0 or n < min {
            min = n
        }
        if n > max {
            max = n
        }
        count[n] += 1
    }
    if max == 0 {
        return true
    }
    let mutable code = 0
    let mutable nextcode: [integer; MAX_CODE_LEN] = ([integer; 16])::zero()
    {
        let mutable i = min
        while i <= max {
            code <<= 1
            nextcode[i] = code
            code += count[i]
            i += 1
        }
    }
    if code != 1 << (max as uint) and not (code == 1 and max == 1) {
        return false
    }
    h.min = min
    if max > HUFFMAN_CHUNK_BITS {
        let num_links = 1 << ((max as uint) - HUFFMAN_CHUNK_BITS)
        h.link_mask = (num_links - 1) as uint32
        let link = nextcode[HUFFMAN_CHUNK_BITS + 1] >> 1
        h.links = ([[uint32]])::with_length(HUFFMAN_NUM_CHUNKS - link)
        {
            let mutable j = link as uint
            while j < HUFFMAN_NUM_CHUNKS {
                let mutable reverse = bits::reverse16(j as uint16) as integer
                reverse >>= (16 - HUFFMAN_CHUNK_BITS) as uint
                let off = j - (link as uint)
                if SANITY and h.chunks[reverse] != 0 {
                    panic("impossible: overwriting existing chunk")
                }
                h.chunks[reverse] = ((off << HUFFMAN_VALUE_SHIFT) | (HUFFMAN_CHUNK_BITS + 1)) as uint32
                h.links[off] = ([uint32])::with_length(num_links)
                j += 1
            }
        }
    }
    for (i, n) in lengths {
        if n == 0 {
            continue
        }
        let code = nextcode[n]
        nextcode[n] += 1
        let chunk = ((i << HUFFMAN_VALUE_SHIFT) | n) as uint32
        let mutable reverse = bits::reverse16(code as uint16) as integer
        reverse >>= (16 - n) as uint
        if n <= HUFFMAN_CHUNK_BITS {
            {
                let mutable off = reverse
                while off < h.chunks.length() {
                    if SANITY and h.chunks[off] != 0 {
                        panic("impossible: overwriting existing chunk")
                    }
                    h.chunks[off] = chunk
                    off += 1 << (n as uint)
                }
            }
        } else {
            let j = reverse & (HUFFMAN_NUM_CHUNKS - 1)
            if SANITY and h.chunks[j] & HUFFMAN_COUNT_MASK != HUFFMAN_CHUNK_BITS + 1 {
                panic("impossible: not an indirect chunk")
            }
            let value = h.chunks[j] >> HUFFMAN_VALUE_SHIFT
            let mutable linktab = h.links[value]
            reverse >>= HUFFMAN_CHUNK_BITS
            {
                let mutable off = reverse
                while off < linktab.length() {
                    if SANITY and linktab[off] != 0 {
                        panic("impossible: overwriting existing chunk")
                    }
                    linktab[off] = chunk
                    off += 1 << ((n - HUFFMAN_CHUNK_BITS) as uint)
                }
            }
        }
    }
    if SANITY {
        for (i, chunk) in h.chunks {
            if chunk == 0 {
                if code == 1 and i % 2 == 1 {
                    continue
                }
                panic("impossible: missing chunk")
            }
        }
        for linktab in h.links {
            for chunk in linktab {
                if chunk == 0 {
                    panic("impossible: missing chunk")
                }
            }
        }
    }
    return true
}

// The actual read interface needed by `new_reader`.
// If the passed in `io::Reader` does not also have ReadByte,
// the `new_reader` will introduce its own buffering.
export interface Reader extends io::Reader, io::ByteReader {}

// Decompress state.
struct Decompressor {
    r: Reader,
    r_buf: &bufio::Reader,
    roffset: int64,
    b: uint32,
    nb: uint,
    h1: HuffmanDecoder,
    h2: HuffmanDecoder,
    bits: &[integer; MAX_NUM_LIT + MAX_NUM_DIST],
    codebits: &[integer; NUM_CODES],
    dict: DictDecoder,
    buf: [byte; 4],
    step: (&Decompressor) -> unit,
    step_state: integer,
    final: boolean,
    err: Error,
    to_read: [byte],
    hl: &HuffmanDecoder,
    hd: &HuffmanDecoder,
    copy_len: integer,
    copy_dist: integer,
}

function (mutable f: &Decompressor).next_block() {
    while f.nb < 1 + 2 {
        {
            f.err = f.more_bits()
            if f.err != nil {
                return
            }
        }
    }
    f.final = f.b & 1 == 1
    f.b >>= 1
    let typ = f.b & 3
    f.b >>= 2
    f.nb -= 1 + 2
    when typ is {
        0 => {
            f.data_block()
        }
        1 => {
            f.hl = &fixed_huffman_decoder
            f.hd = nil
            f.huffman_block()
        }
        2 => {
            {
                f.err = f.read_huffman()
                if f.err != nil {
                    break
                }
            }
            f.hl = &f.h1
            f.hd = &f.h2
            f.huffman_block()
        }
        _ => {
            f.err = f.roffset as CorruptInputError
        }
    }
}

export function (mutable f: &Decompressor).read(b: [byte]) -> (integer, Error) {
    loop {
        if f.to_read.length() > 0 {
            let n = b.copy_from(f.to_read)
            f.to_read = f.to_read[n..]
            if f.to_read.length() == 0 {
                return (n, f.err)
            }
            return (n, nil)
        }
        if f.err != nil {
            return (0, f.err)
        }
        f.step(f)
        if f.err != nil and f.to_read.length() == 0 {
            f.to_read = f.dict.read_flush()
        }
    }
}

export function (f: &Decompressor).close() -> Error {
    if f.err == io::eof {
        return nil
    }
    return f.err
}

let code_order = ([integer; 19]) { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

function (mutable f: &Decompressor).read_huffman() -> Error {
    while f.nb < 5 + 5 + 4 {
        {
            let err = f.more_bits()
            if err != nil {
                return err
            }
        }
    }
    let nlit = ((f.b & 0x1F) as integer) + 257
    if nlit > MAX_NUM_LIT {
        return f.roffset as CorruptInputError
    }
    f.b >>= 5
    let ndist = ((f.b & 0x1F) as integer) + 1
    if ndist > MAX_NUM_DIST {
        return f.roffset as CorruptInputError
    }
    f.b >>= 5
    let nclen = ((f.b & 0xF) as integer) + 4
    f.b >>= 4
    f.nb -= 5 + 5 + 4
    {
        let mutable i = 0
        while i < nclen {
            while f.nb < 3 {
                {
                    let err = f.more_bits()
                    if err != nil {
                        return err
                    }
                }
            }
            f.codebits[code_order[i]] = (f.b & 0x7) as integer
            f.b >>= 3
            f.nb -= 3
            i += 1
        }
    }
    {
        let mutable i = nclen
        while i < code_order.length() {
            f.codebits[code_order[i]] = 0
            i += 1
        }
    }
    if not f.h1.init(f.codebits[0..]) {
        return f.roffset as CorruptInputError
    }
    {
        let mutable i = 0
        let n = nlit + ndist
        while i < n {
            let (x, err) = f.huff_sym(&f.h1)
            if err != nil {
                return err
            }
            if x < 16 {
                f.bits[i] = x
                i += 1
                continue
            }
            let mutable rep: integer = 0
            let mutable nb: uint = 0
            let mutable b: integer = 0
            when x is {
                16 => {
                    rep = 3
                    nb = 2
                    if i == 0 {
                        return f.roffset as CorruptInputError
                    }
                    b = f.bits[i - 1]
                }
                17 => {
                    rep = 3
                    nb = 3
                    b = 0
                }
                18 => {
                    rep = 11
                    nb = 7
                    b = 0
                }
                _ => {
                    return "unexpected length code" as InternalError
                }
            }
            while f.nb < nb {
                {
                    let err = f.more_bits()
                    if err != nil {
                        return err
                    }
                }
            }
            rep += (f.b & (((1 << nb) - 1) as uint32)) as integer
            f.b >>= nb
            f.nb -= nb
            if i + rep > n {
                return f.roffset as CorruptInputError
            }
            {
                let mutable j = 0
                while j < rep {
                    f.bits[i] = b
                    i += 1
                    j += 1
                }
            }
        }
    }
    if not f.h1.init(f.bits[0..<nlit]) or not f.h2.init(f.bits[nlit..<nlit + ndist]) {
        return f.roffset as CorruptInputError
    }
    if f.h1.min < f.bits[END_BLOCK_MARKER] {
        f.h1.min = f.bits[END_BLOCK_MARKER]
    }
    return nil
}

// Decode a single Huffman block from f.
// hl and hd are the Huffman states for the lit/length values
// and the distance values, respectively. If hd == nil, using the
// fixed distance encoding associated with fixed Huffman blocks.
function (mutable f: &Decompressor).huffman_block() {
    const STATE_INIT = 0
    const STATE_DICT = 1
    when f.step_state is {
        STATE_INIT => {
            jump 'read_literal
        }
        STATE_DICT => {
            jump 'copy_history
        }
    }
    label 'read_literal:
    {
        let (v, mutable err) = f.huff_sym(f.hl)
        if err != nil {
            f.err = err
            return
        }
        let mutable n: uint = 0
        let mutable length: integer = 0
        when {
            v < 256 => {
                f.dict.write_byte(v as byte)
                if f.dict.avail_write() == 0 {
                    f.to_read = f.dict.read_flush()
                    f.step = (&Decompressor)::huffman_block
                    f.step_state = STATE_INIT
                    return
                }
                jump 'read_literal
            }
            v == 256 => {
                f.finish_block()
                return
            }
            v < 265 => {
                length = v - (257 - 3)
                n = 0
            }
            v < 269 => {
                length = v * 2 - (265 * 2 - 11)
                n = 1
            }
            v < 273 => {
                length = v * 4 - (269 * 4 - 19)
                n = 2
            }
            v < 277 => {
                length = v * 8 - (273 * 8 - 35)
                n = 3
            }
            v < 281 => {
                length = v * 16 - (277 * 16 - 67)
                n = 4
            }
            v < 285 => {
                length = v * 32 - (281 * 32 - 131)
                n = 5
            }
            v < MAX_NUM_LIT => {
                length = 258
                n = 0
            }
            _ => {
                f.err = f.roffset as CorruptInputError
                return
            }
        }
        if n > 0 {
            while f.nb < n {
                {
                    err = f.more_bits()
                    if err != nil {
                        f.err = err
                        return
                    }
                }
            }
            length += (f.b & (((1 << n) - 1) as uint32)) as integer
            f.b >>= n
            f.nb -= n
        }
        let mutable dist: integer = 0
        if f.hd == nil {
            while f.nb < 5 {
                {
                    err = f.more_bits()
                    if err != nil {
                        f.err = err
                        return
                    }
                }
            }
            dist = bits::reverse8(((f.b & 0x1F) << 3) as uint8) as integer
            f.b >>= 5
            f.nb -= 5
        } else {
            {
                (dist, err) = f.huff_sym(f.hd)
                if err != nil {
                    f.err = err
                    return
                }
            }
        }
        when {
            dist < 4 => {
                dist += 1
            }
            dist < MAX_NUM_DIST => {
                let nb = ((dist - 2) as uint) >> 1
                let mutable extra = (dist & 1) << nb
                while f.nb < nb {
                    {
                        err = f.more_bits()
                        if err != nil {
                            f.err = err
                            return
                        }
                    }
                }
                extra |= (f.b & (((1 << nb) - 1) as uint32)) as integer
                f.b >>= nb
                f.nb -= nb
                dist = (1 << (nb + 1)) + 1 + extra
            }
            _ => {
                f.err = f.roffset as CorruptInputError
                return
            }
        }
        if dist > f.dict.hist_size() {
            f.err = f.roffset as CorruptInputError
            return
        }
        (f.copy_len, f.copy_dist) = (length, dist)
        jump 'copy_history
    }
    label 'copy_history:
    {
        let mutable cnt = f.dict.try_write_copy(f.copy_dist, f.copy_len)
        if cnt == 0 {
            cnt = f.dict.write_copy(f.copy_dist, f.copy_len)
        }
        f.copy_len -= cnt
        if f.dict.avail_write() == 0 or f.copy_len > 0 {
            f.to_read = f.dict.read_flush()
            f.step = (&Decompressor)::huffman_block
            f.step_state = STATE_DICT
            return
        }
        jump 'read_literal
    }
}

// Copy a single uncompressed data block from input to output.
function (mutable f: &Decompressor).data_block() {
    f.nb = 0
    f.b = 0
    let (nr, err) = io::read_full(f.r, f.buf[0..<4])
    f.roffset += nr as int64
    if err != nil {
        f.err = no_eof(err)
        return
    }
    let n = (f.buf[0] as integer) | ((f.buf[1] as integer) << 8)
    let nn = (f.buf[2] as integer) | ((f.buf[3] as integer) << 8)
    if nn as uint16 != (~n) as uint16 {
        f.err = f.roffset as CorruptInputError
        return
    }
    if n == 0 {
        f.to_read = f.dict.read_flush()
        f.finish_block()
        return
    }
    f.copy_len = n
    f.copy_data()
}

// Decompressor.copy_data copies f.copyLen bytes from the underlying reader into f.hist.
// It pauses for reads when f.hist is full.
function (mutable f: &Decompressor).copy_data() {
    let mutable buf = f.dict.write_slice()
    if buf.length() > f.copy_len {
        buf = buf[..<f.copy_len]
    }
    let (cnt, err) = io::read_full(f.r, buf)
    f.roffset += cnt as int64
    f.copy_len -= cnt
    f.dict.write_mark(cnt)
    if err != nil {
        f.err = no_eof(err)
        return
    }
    if f.dict.avail_write() == 0 or f.copy_len > 0 {
        f.to_read = f.dict.read_flush()
        f.step = (&Decompressor)::copy_data
        return
    }
    f.finish_block()
}

function (mutable f: &Decompressor).finish_block() {
    if f.final {
        if f.dict.avail_read() > 0 {
            f.to_read = f.dict.read_flush()
        }
        f.err = io::eof
    }
    f.step = (&Decompressor)::next_block
}

// no_eof returns err, unless err == io.EOF, in which case it returns io.ErrUnexpectedEOF.
function no_eof(e: Error) -> Error {
    if e == io::eof {
        return io::err_unexpected_eof
    }
    return e
}

function (mutable f: &Decompressor).more_bits() -> Error {
    let (c, err) = f.r.read_byte()
    if err != nil {
        return no_eof(err)
    }
    f.roffset += 1
    f.b |= (c as uint32) << f.nb
    f.nb += 8
    return nil
}

// Read the next Huffman-encoded symbol from f according to h.
function (mutable f: &Decompressor).huff_sym(h: &HuffmanDecoder) -> (integer, Error) {
    let mutable n = h.min as uint
    let mutable nb = f.nb
    let mutable b = f.b
    loop {
        while nb < n {
            let (c, err) = f.r.read_byte()
            if err != nil {
                f.b = b
                f.nb = nb
                return (0, no_eof(err))
            }
            f.roffset += 1
            b |= (c as uint32) << (nb & 31)
            nb += 8
        }
        let mutable chunk = h.chunks[b & (HUFFMAN_NUM_CHUNKS - 1)]
        n = (chunk & HUFFMAN_COUNT_MASK) as uint
        if n > HUFFMAN_CHUNK_BITS {
            chunk = h.links[chunk >> HUFFMAN_VALUE_SHIFT][(b >> HUFFMAN_CHUNK_BITS) & h.link_mask]
            n = (chunk & HUFFMAN_COUNT_MASK) as uint
        }
        if n <= nb {
            if n == 0 {
                f.b = b
                f.nb = nb
                f.err = f.roffset as CorruptInputError
                return (0, f.err)
            }
            f.b = b >> (n & 31)
            f.nb = nb - n
            return ((chunk >> HUFFMAN_VALUE_SHIFT) as integer, nil)
        }
    }
}

function (mutable f: &Decompressor).make_reader(r: io::Reader) {
    {
        let (rr, ok) = try_as<Reader>(r)
        if ok {
            f.r_buf = nil
            f.r = rr
            return
        }
    }
    if f.r_buf != nil {
        f.r_buf.reset(r)
    } else {
        f.r_buf = bufio::new_reader(r)
    }
    f.r = f.r_buf
}

function fixed_huffman_decoder_init() {
    fixed_once.do(function() {
        let mutable bits: [integer; 288] = ([integer; 288])::zero()
        {
            let mutable i = 0
            while i < 144 {
                bits[i] = 8
                i += 1
            }
        }
        {
            let mutable i = 144
            while i < 256 {
                bits[i] = 9
                i += 1
            }
        }
        {
            let mutable i = 256
            while i < 280 {
                bits[i] = 7
                i += 1
            }
        }
        {
            let mutable i = 280
            while i < 288 {
                bits[i] = 8
                i += 1
            }
        }
        fixed_huffman_decoder.init(bits[..])
    })
}

export function (mutable f: &Decompressor).reset(r: io::Reader, dict: [byte]) -> Error {
    *f = Decompressor { r_buf: f.r_buf, bits: f.bits, codebits: f.codebits, dict: f.dict, step: (&Decompressor)::next_block }
    f.make_reader(r)
    f.dict.init(MAX_MATCH_OFFSET, dict)
    return nil
}

// new_reader returns a new ReadCloser that can be used
// to read the uncompressed version of r.
// If r does not also implement `io::ByteReader`,
// the decompressor may read more data than necessary from r.
// The reader returns `io::eof` after the final block in the DEFLATE stream has
// been encountered. Any trailing data after the final block is ignored.
// The `io::ReadCloser` returned by NewReader also implements `Resetter`.
export function new_reader(r: io::Reader) -> io::ReadCloser {
    fixed_huffman_decoder_init()
    let mutable f = Decompressor {}
    f.make_reader(r)
    f.bits = &([integer; MAX_NUM_LIT + MAX_NUM_DIST])::zero()
    f.codebits = &([integer; NUM_CODES])::zero()
    f.step = (&Decompressor)::next_block
    f.dict.init(MAX_MATCH_OFFSET, nil)
    return &f
}

// new_reader_dict is like `new_reader` but initializes the reader
// with a preset dictionary. The returned reader behaves as if
// the uncompressed data stream started with the given dictionary,
// which has already been read. NewReaderDict is typically used
// to read data compressed by `new_writer_dict`.
// The ReadCloser returned by NewReaderDict also implements `Resetter`.
export function new_reader_dict(r: io::Reader, dict: [byte]) -> io::ReadCloser {
    fixed_huffman_decoder_init()
    let mutable f = Decompressor {}
    f.make_reader(r)
    f.bits = &([integer; MAX_NUM_LIT + MAX_NUM_DIST])::zero()
    f.codebits = &([integer; NUM_CODES])::zero()
    f.step = (&Decompressor)::next_block
    f.dict.init(MAX_MATCH_OFFSET, dict)
    return &f
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/bits.go
module zstd

import math.bits

// Block is the data for a single compressed block.
// The data starts immediately after the 3 byte block header,
// and is Block_Size bytes long.
type Block = [byte]

// BitReader reads a bit stream going forward.
struct BitReader {
    r: &Reader,
    data: Block,
    off: uint32,
    bits: uint32,
    cnt: uint32,
}

// Reader.make_bit_reader makes a bit reader starting at off.
function (r: &Reader).make_bit_reader(data: Block, off: integer) -> BitReader {
    return BitReader { r: r, data: data, off: off as uint32 }
}

// BitReader.more_bits is called to read more bits.
// This ensures that at least 16 bits are available.
function (mutable br: &BitReader).more_bits() -> Error {
    while br.cnt < 16 {
        if br.off >= br.data.length() as uint32 {
            return br.r.make_eof_error(br.off as integer)
        }
        let c = br.data[br.off]
        br.off += 1
        br.bits |= (c as uint32) << br.cnt
        br.cnt += 8
    }
    return nil
}

// BitReader.val is called to fetch a value of b bits.
function (mutable br: &BitReader).val(b: uint8) -> uint32 {
    let r = br.bits & ((1 << b) - 1)
    br.bits >>= b
    br.cnt -= b as uint32
    return r
}

// BitReader.backup steps back to the last byte we used.
function (mutable br: &BitReader).backup() {
    while br.cnt >= 8 {
        br.off -= 1
        br.cnt -= 8
    }
}

// BitReader.make_error returns an error at the current offset wrapping a string.
function (mutable br: &BitReader).make_error(msg: string) -> Error {
    return br.r.make_error(br.off as integer, msg)
}

// ReverseBitReader reads a bit stream in reverse.
struct ReverseBitReader {
    r: &Reader,
    data: Block,
    off: uint32,
    start: uint32,
    bits: uint32,
    cnt: uint32,
}

// Reader.make_reverse_bit_reader makes a reverseBitReader reading backward
// from off to start. The bitstream starts with a 1 bit in the last
// byte, at off.
function (mutable r: &Reader).make_reverse_bit_reader(data: Block, off: integer, start: integer) -> (ReverseBitReader, Error) {
    let stream_start = data[off]
    if stream_start == 0 {
        return (ReverseBitReader {}, r.make_error(off, "zero byte at reverse bit stream start"))
    }
    let rbr = ReverseBitReader {
        r: r,
        data: data,
        off: off as uint32,
        start: start as uint32,
        bits: stream_start as uint32,
        cnt: (7 - bits::leading_zeros8(stream_start)) as uint32,
    }
    return (rbr, nil)
}

// ReverseBitReader.val is called to fetch a value of b bits.
function (mutable rbr: &ReverseBitReader).val(b: uint8) -> (uint32, Error) {
    if not rbr.fetch(b) {
        return (0, rbr.r.make_eof_error(rbr.off as integer))
    }
    rbr.cnt -= b as uint32
    let v = (rbr.bits >> rbr.cnt) & ((1 << b) - 1)
    return (v, nil)
}

// ReverseBitReader.fetch is called to ensure that at least b bits are available.
// It reports false if this can't be done,
// in which case only rbr.cnt bits are available.
function (mutable rbr: &ReverseBitReader).fetch(b: uint8) -> boolean {
    while rbr.cnt < b as uint32 {
        if rbr.off <= rbr.start {
            return false
        }
        rbr.off -= 1
        let c = rbr.data[rbr.off]
        rbr.bits <<= 8
        rbr.bits |= c as uint32
        rbr.cnt += 8
    }
    return true
}

// ReverseBitReader.make_error returns an error at the current offset wrapping a string.
function (mutable rbr: &ReverseBitReader).make_error(msg: string) -> Error {
    return rbr.r.make_error(rbr.off as integer, msg)
}

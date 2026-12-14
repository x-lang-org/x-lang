// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/bzip2/bit_reader.go
module bzip2

import bufio
import io

// BitReader wraps an io.Reader and provides the ability to read values,
// bit-by-bit, from it. Its Read* methods don't return the usual error
// because the error handling was verbose. Instead, any error is kept and can
// be checked afterwards.
struct BitReader {
    r: io::ByteReader,
    n: uint64,
    bits: uint,
    err_field: Error,
}

// new_bit_reader returns a new bitReader reading from r. If r is not
// already an io.ByteReader, it will be converted via a bufio.Reader.
function new_bit_reader(r: io::Reader) -> BitReader {
    let (mutable byter, ok) = try_as<io::ByteReader>(r)
    if not ok {
        byter = bufio::new_reader(r)
    }
    return BitReader { r: byter }
}

// BitReader.read_bits64 reads the given number of bits and returns them in the
// least-significant part of a uint64. In the event of an error, it returns 0
// and the error can be obtained by calling bitReader.Err().
export function (mutable br: &BitReader).read_bits64(bits: uint) -> uint64 {
    let mutable n: uint64 = 0
    while bits > br.bits {
        let (b, mutable err) = br.r.read_byte()
        if err == io::eof {
            err = io::err_unexpected_eof
        }
        if err != nil {
            br.err_field = err
            return 0
        }
        br.n <<= 8
        br.n |= b as uint64
        br.bits += 8
    }
    n = (br.n >> (br.bits - bits)) & ((1 << bits) - 1)
    br.bits -= bits
    return n
}

export function (mutable br: &BitReader).read_bits(bits: uint) -> integer {
    let n64 = br.read_bits64(bits)
    return n64 as integer
}

export function (mutable br: &BitReader).read_bit() -> boolean {
    let n = br.read_bits(1)
    return n != 0
}

export function (br: &BitReader).err() -> Error {
    return br.err_field
}

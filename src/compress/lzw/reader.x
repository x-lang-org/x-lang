// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package lzw implements the Lempel-Ziv-Welch compressed data format,
// described in T. A. Welch, “A Technique for High-Performance Data
// Compression”, Computer, 17(6) (June 1984), pp 8-19.
//
// In particular, it implements LZW as used by the GIF and PDF file
// formats, which means variable-width codes up to 12 bits and the first
// two non-literal codes are a clear code and an EOF code.
//
// The TIFF file format uses a similar but incompatible version of the LZW
// algorithm. See the [golang.org/x/image/tiff/lzw] package for an
// implementation.

// Translated from go1.27.5 src/compress/lzw/reader.go
module lzw

import bufio
import errors
import fmt
import io

// Order specifies the bit ordering in an LZW data stream.
export type Order = integer

// LSB means Least Significant Bits first, as used in the GIF file format.
export const LSB: Order = 0

// MSB means Most Significant Bits first, as used in the TIFF and PDF
// file formats.
export const MSB: Order = 1

const MAX_WIDTH = 12

const DECODER_INVALID_CODE = 0xffff

const FLUSH_BUFFER = 1 << MAX_WIDTH

// Reader is an `io::Reader` which can be used to read compressed data in the
// LZW format.
export struct Reader {
    r: io::ByteReader,
    bits: uint32,
    n_bits: uint,
    width: uint,
    read_field: (&Reader) -> (uint16, Error),
    lit_width: integer,
    err: Error,
    clear: uint16,
    eof: uint16,
    hi: uint16,
    overflow: uint16,
    last: uint16,
    suffix: [uint8; 1 << MAX_WIDTH],
    prefix: [uint16; 1 << MAX_WIDTH],
    output: [byte; 2 * 1 << MAX_WIDTH],
    o: integer,
    to_read: [byte],
}

// Reader.read_lsb returns the next code for "Least Significant Bits first" data.
function (mutable r: &Reader).read_lsb() -> (uint16, Error) {
    while r.n_bits < r.width {
        let (x, err) = r.r.read_byte()
        if err != nil {
            return (0, err)
        }
        r.bits |= (x as uint32) << r.n_bits
        r.n_bits += 8
    }
    let code = (r.bits & ((1 << r.width) - 1)) as uint16
    r.bits >>= r.width
    r.n_bits -= r.width
    return (code, nil)
}

// Reader.read_msb returns the next code for "Most Significant Bits first" data.
function (mutable r: &Reader).read_msb() -> (uint16, Error) {
    while r.n_bits < r.width {
        let (x, err) = r.r.read_byte()
        if err != nil {
            return (0, err)
        }
        r.bits |= (x as uint32) << (24 - r.n_bits)
        r.n_bits += 8
    }
    let code = (r.bits >> (32 - r.width)) as uint16
    r.bits <<= r.width
    r.n_bits -= r.width
    return (code, nil)
}

// Reader.read implements io.Reader, reading uncompressed bytes from its underlying reader.
export function (mutable r: &Reader).read(b: [byte]) -> (integer, Error) {
    loop {
        if r.to_read.length() > 0 {
            let n = b.copy_from(r.to_read)
            r.to_read = r.to_read[n..]
            return (n, nil)
        }
        if r.err != nil {
            return (0, r.err)
        }
        r.decode()
    }
}

// Reader.decode decompresses bytes from r and leaves them in d.toRead.
// read specifies how to decode bytes into codes.
// litWidth is the width in bits of literal codes.
function (mutable r: &Reader).decode() {
    label 'loop:
    loop {
        let (code, mutable err) = r.read_field(r)
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            r.err = err
            break
        }
        when {
            code < r.clear => {
                r.output[r.o] = code as uint8
                r.o += 1
                if r.last != DECODER_INVALID_CODE {
                    r.suffix[r.hi] = code as uint8
                    r.prefix[r.hi] = r.last
                }
            }
            code == r.clear => {
                r.width = 1 + (r.lit_width as uint)
                r.hi = r.eof
                r.overflow = 1 << r.width
                r.last = DECODER_INVALID_CODE
                continue
            }
            code == r.eof => {
                r.err = io::eof
                break 'loop
            }
            code <= r.hi => {
                let mutable c = code
                let mutable i = r.output.length() - 1
                if code == r.hi and r.last != DECODER_INVALID_CODE {
                    c = r.last
                    while c >= r.clear {
                        c = r.prefix[c]
                    }
                    r.output[i] = c as uint8
                    i -= 1
                    c = r.last
                }
                while c >= r.clear {
                    r.output[i] = r.suffix[c]
                    i -= 1
                    c = r.prefix[c]
                }
                r.output[i] = c as uint8
                r.o += r.output[r.o..].copy_from(r.output[i..])
                if r.last != DECODER_INVALID_CODE {
                    r.suffix[r.hi] = c as uint8
                    r.prefix[r.hi] = r.last
                }
            }
            _ => {
                r.err = errors::new("lzw: invalid code")
                break 'loop
            }
        }
        (r.last, r.hi) = (code, r.hi + 1)
        if r.hi >= r.overflow {
            if r.hi > r.overflow {
                panic("unreachable")
            }
            if r.width == MAX_WIDTH {
                r.last = DECODER_INVALID_CODE
                r.hi -= 1
            } else {
                r.width += 1
                r.overflow = 1 << r.width
            }
        }
        if r.o >= FLUSH_BUFFER {
            break
        }
    }
    r.to_read = r.output[..<r.o]
    r.o = 0
}

let err_closed = errors::new("lzw: reader/writer is closed")

// Reader.close closes the `Reader` and returns an error for any future read operation.
// It does not close the underlying `io::Reader`.
export function (mutable r: &Reader).close() -> Error {
    r.err = err_closed
    return nil
}

// Reader.reset clears the `Reader`'s state and allows it to be reused again
// as a new `Reader`.
export function (mutable r: &Reader).reset(src: io::Reader, order: Order, lit_width: integer) {
    *r = Reader {}
    r.init(src, order, lit_width)
}

// new_reader creates a new `io::ReadCloser`.
// Reads from the returned `io::ReadCloser` read and decompress data from r.
// If r does not also implement `io::ByteReader`,
// the decompressor may read more data than necessary from r.
// It is the caller's responsibility to call Close on the ReadCloser when
// finished reading.
// The number of bits to use for literal codes, litWidth, must be in the
// range [2,8] and is typically 8. It must equal the litWidth
// used during compression.
// It is guaranteed that the underlying type of the returned `io::ReadCloser`
// is a *`Reader`.
export function new_reader(r: io::Reader, order: Order, lit_width: integer) -> io::ReadCloser {
    return new_reader_inner(r, order, lit_width)
}

function new_reader_inner(src: io::Reader, order: Order, lit_width: integer) -> &Reader {
    let mutable r = &Reader {}
    r.init(src, order, lit_width)
    return r
}

function (mutable r: &Reader).init(src: io::Reader, order: Order, lit_width: integer) {
    when order is {
        LSB => {
            r.read_field = (&Reader)::read_lsb
        }
        MSB => {
            r.read_field = (&Reader)::read_msb
        }
        _ => {
            r.err = errors::new("lzw: unknown order")
            return
        }
    }
    if lit_width < 2 or 8 < lit_width {
        r.err = fmt::errorf("lzw: litWidth %d out of range", lit_width)
        return
    }
    let (mutable br, ok) = try_as<io::ByteReader>(src)
    if not ok and src != nil {
        br = bufio::new_reader(src)
    }
    r.r = br
    r.lit_width = lit_width
    r.width = 1 + (lit_width as uint)
    r.clear = (1 as uint16) << (lit_width as uint)
    (r.eof, r.hi) = (r.clear + 1, r.clear + 1)
    r.overflow = (1 as uint16) << r.width
    r.last = DECODER_INVALID_CODE
}

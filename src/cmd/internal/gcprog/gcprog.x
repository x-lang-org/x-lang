// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gcprog implements an encoder for packed GC pointer bitmaps,
// known as GC programs.
//
// # Program Format
//
// The GC program encodes a sequence of 0 and 1 bits indicating scalar or pointer words in an object.
// The encoding is a simple Lempel-Ziv program, with codes to emit literal bits and to repeat the
// last n bits c times.
//
// The possible codes are:
//
//	00000000: stop
//	0nnnnnnn: emit n bits copied from the next (n+7)/8 bytes, least significant bit first
//	10000000 n c: repeat the previous n bits c times; n, c are varints
//	1nnnnnnn c: repeat the previous n bits c times; c is a varint
//
// The numbers n and c, when they follow a code, are encoded as varints
// using the same encoding as encoding/binary's Uvarint.

// Translated from go1.27.5 src/cmd/internal/gcprog/gcprog.go
module gcprog

import fmt
import io

const PROG_MAX_LITERAL = 127

// A Writer is an encoder for GC programs.
// The typical use of a Writer is to call Init, maybe call Debug,
// make a sequence of Ptr, Advance, Repeat, and Append calls
// to describe the data type, and then finally call End.
export struct Writer {
    write_byte: (byte) -> unit,
    index: int64,
    b: [byte; PROG_MAX_LITERAL],
    nb: integer,
    debug_field: io::Writer,
    debug_buf: [byte],
}

// Writer.init initializes w to write a new GC program
// by calling writeByte for each byte in the program.
export function (mutable w: &Writer).init(write_byte: (byte) -> unit) {
    w.write_byte = write_byte
}

// Writer.debug causes the writer to print a debugging trace to out
// during future calls to methods like Ptr, Advance, and End.
// It also enables debugging checks during the encoding.
export function (mutable w: &Writer).debug(out: io::Writer) {
    w.debug_field = out
}

// Writer.byte writes the byte x to the output.
function (mutable w: &Writer).byte(x: byte) {
    if w.debug_field != nil {
        w.debug_buf = w.debug_buf.appending(x)
    }
    w.write_byte(x)
}

// Writer.end marks the end of the program, writing any remaining bytes.
export function (mutable w: &Writer).end() {
    w.flushlit()
    w.byte(0)
    if w.debug_field != nil {
        let index = progbits(w.debug_buf)
        if index != w.index {
            println("gcprog: End wrote program for", index, "bits, but current index is", w.index)
            panic("gcprog: out of sync")
        }
    }
}

// Writer.ptr emits a 1 into the bit stream at the given bit index.
// that is, it records that the index'th word in the object memory is a pointer.
// Any bits between the current index and the new index
// are set to zero, meaning the corresponding words are scalars.
export function (mutable w: &Writer).ptr(index: int64) {
    if index < w.index {
        println("gcprog: Ptr at index", index, "but current index is", w.index)
        panic("gcprog: invalid Ptr index")
    }
    w.zero_until(index)
    if w.debug_field != nil {
        fmt::fprintf(w.debug_field, "gcprog: ptr at %d\n", index)
    }
    w.lit(1)
}

// Writer.repeat emits an instruction to repeat the description
// of the last n words c times (including the initial description, c+1 times in total).
export function (mutable w: &Writer).repeat(n: int64, c: int64) {
    if n == 0 or c == 0 {
        return
    }
    w.flushlit()
    if w.debug_field != nil {
        fmt::fprintf(w.debug_field, "gcprog: repeat %d × %d\n", n, c)
    }
    if n < 128 {
        w.byte(0x80 | (n as byte))
    } else {
        w.byte(0x80)
        w.varint(n)
    }
    w.varint(c)
    w.index += n * c
}

// Writer.zero_until adds zeros to the bit stream until reaching the given index;
// that is, it records that the words from the most recent pointer until
// the index'th word are scalars.
// ZeroUntil is usually called in preparation for a call to Repeat, Append, or End.
export function (mutable w: &Writer).zero_until(index: int64) {
    if index < w.index {
        println("gcprog: Advance", index, "but index is", w.index)
        panic("gcprog: invalid Advance index")
    }
    let skip = index - w.index
    if skip == 0 {
        return
    }
    if skip < 4 * 8 {
        if w.debug_field != nil {
            fmt::fprintf(w.debug_field, "gcprog: advance to %d by literals\n", index)
        }
        {
            let mutable i = 0 as int64
            while i < skip {
                w.lit(0)
                i += 1
            }
        }
        return
    }
    if w.debug_field != nil {
        fmt::fprintf(w.debug_field, "gcprog: advance to %d by repeat\n", index)
    }
    w.lit(0)
    w.flushlit()
    w.repeat(1, skip - 1)
}

// progbits returns the length of the bit stream encoded by the program p.
function progbits(mutable p: [byte]) -> int64 {
    let mutable n: int64 = 0
    while p.length() > 0 {
        let x = p[0]
        p = p[1..]
        if x == 0 {
            break
        }
        if x & 0x80 == 0 {
            let count = x & ~(0x80 as byte)
            n += count as int64
            p = p[(count + 7) / 8..]
            continue
        }
        let mutable nbit = (x & ~(0x80 as byte)) as int64
        if nbit == 0 {
            (nbit, p) = readvarint(p)
        }
        let mutable count: int64 = 0
        (count, p) = readvarint(p)
        n += nbit * count
    }
    if p.length() > 0 {
        println("gcprog: found end instruction after", n, "ptrs, with", p.length(), "bytes remaining")
        panic("gcprog: extra data at end of program")
    }
    return n
}

// readvarint reads a varint from p, returning the value and the remainder of p.
function readvarint(mutable p: [byte]) -> (int64, [byte]) {
    let mutable v: int64 = 0
    let mutable nb: uint = 0
    loop {
        let c = p[0]
        p = p[1..]
        v |= ((c & ~(0x80 as byte)) as int64) << nb
        nb += 7
        if c & 0x80 == 0 {
            break
        }
    }
    return (v, p)
}

// Writer.lit adds a single literal bit to w.
function (mutable w: &Writer).lit(x: byte) {
    if w.nb == PROG_MAX_LITERAL {
        w.flushlit()
    }
    w.b[w.nb] = x
    w.nb += 1
    w.index += 1
}

// Writer.varint emits the varint encoding of x.
function (mutable w: &Writer).varint(mutable x: int64) {
    if x < 0 {
        panic("gcprog: negative varint")
    }
    while x >= 0x80 {
        w.byte((0x80 | x) as byte)
        x >>= 7
    }
    w.byte(x as byte)
}

// Writer.flushlit flushes any pending literal bits.
function (mutable w: &Writer).flushlit() {
    if w.nb == 0 {
        return
    }
    if w.debug_field != nil {
        fmt::fprintf(w.debug_field, "gcprog: flush %d literals\n", w.nb)
        fmt::fprintf(w.debug_field, "\t%v\n", w.b[..<w.nb])
        fmt::fprintf(w.debug_field, "\t%02x", w.nb as byte)
    }
    w.byte(w.nb as byte)
    let mutable bits: uint8 = 0
    {
        let mutable i = 0
        while i < w.nb {
            bits |= w.b[i] << ((i % 8) as uint)
            if (i + 1) % 8 == 0 {
                if w.debug_field != nil {
                    fmt::fprintf(w.debug_field, " %02x", bits)
                }
                w.byte(bits)
                bits = 0
            }
            i += 1
        }
    }
    if w.nb % 8 != 0 {
        if w.debug_field != nil {
            fmt::fprintf(w.debug_field, " %02x", bits)
        }
        w.byte(bits)
    }
    if w.debug_field != nil {
        fmt::fprintf(w.debug_field, "\n")
    }
    w.nb = 0
}

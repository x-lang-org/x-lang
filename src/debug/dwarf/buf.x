// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Buffered reading and decoding of DWARF data streams.

// Translated from go1.27.5 src/debug/dwarf/buf.go
module dwarf

import bytes
import encoding.binary
import strconv

// Data buffer being decoded.
struct Buf {
    dwarf: &Data,
    order: binary::ByteOrder,
    format: DataFormat,
    name: string,
    off: Offset,
    data: [byte],
    err: Error,
}

// Data format, other than byte order. This affects the handling of
// certain field formats.
interface DataFormat {
    private function version() -> integer
    private function dwarf64() -> (boolean, boolean)
    private function addrsize() -> integer
}

// Some parts of DWARF have no data format, e.g., abbrevs.
struct UnknownFormat {}

function (u: UnknownFormat).version() -> integer {
    return 0
}

function (u: UnknownFormat).dwarf64() -> (boolean, boolean) {
    return (false, false)
}

function (u: UnknownFormat).addrsize() -> integer {
    return 0
}

function make_buf(d: &Data, format: DataFormat, name: string, off: Offset, data: [byte]) -> Buf {
    return Buf { dwarf: d, order: d.order, format: format, name: name, off: off, data: data, err: nil }
}

function (mutable b: &Buf).uint8() -> uint8 {
    if b.data.length() < 1 {
        b.error("underflow")
        return 0
    }
    let val = b.data[0]
    b.data = b.data[1..]
    b.off += 1
    return val
}

function (mutable b: &Buf).bytes(n: integer) -> [byte] {
    if n < 0 or b.data.length() < n {
        b.error("underflow")
        return nil
    }
    let data = b.data[0..<n]
    b.data = b.data[n..]
    b.off += n as Offset
    return data
}

function (mutable b: &Buf).skip(n: integer) {
    b.bytes(n)
}

function (mutable b: &Buf).string() -> string {
    let i = bytes::index_byte(b.data, 0)
    if i < 0 {
        b.error("underflow")
        return ""
    }
    let s = b.data[0..<i] as string
    b.data = b.data[i + 1..]
    b.off += (i + 1) as Offset
    return s
}

function (mutable b: &Buf).uint16() -> uint16 {
    let a = b.bytes(2)
    if a == nil {
        return 0
    }
    return b.order.uint16(a)
}

function (mutable b: &Buf).uint24() -> uint32 {
    let a = b.bytes(3)
    if a == nil {
        return 0
    }
    if b.dwarf.big_endian {
        return (a[2] as uint32) | ((a[1] as uint32) << 8) | ((a[0] as uint32) << 16)
    } else {
        return (a[0] as uint32) | ((a[1] as uint32) << 8) | ((a[2] as uint32) << 16)
    }
}

function (mutable b: &Buf).uint32() -> uint32 {
    let a = b.bytes(4)
    if a == nil {
        return 0
    }
    return b.order.uint32(a)
}

function (mutable b: &Buf).uint64() -> uint64 {
    let a = b.bytes(8)
    if a == nil {
        return 0
    }
    return b.order.uint64(a)
}

// Read a varint, which is 7 bits per byte, little endian.
// the 0x80 bit means read another byte.
function (mutable b: &Buf).varint() -> (uint64, uint) {
    let mutable c: uint64 = 0
    let mutable bits: uint = 0
    {
        let mutable i = 0
        while i < b.data.length() {
            let byte_val = b.data[i]
            c |= ((byte_val & 0x7F) as uint64) << bits
            bits += 7
            if byte_val & 0x80 == 0 {
                b.off += (i + 1) as Offset
                b.data = b.data[i + 1..]
                return (c, bits)
            }
            i += 1
        }
    }
    return (0, 0)
}

// Unsigned int is just a varint.
function (mutable b: &Buf).uint() -> uint64 {
    let (x, bits) = b.varint()
    if bits == 0 {
        b.error("underflow")
    }
    return x
}

// Signed int is a sign-extended varint.
function (mutable b: &Buf).int() -> int64 {
    let (ux, bits) = b.varint()
    let mutable x = ux as int64
    if x & (1 << (bits - 1)) != 0 {
        x |= -1 << bits
    }
    if bits == 0 {
        b.error("underflow")
    }
    return x
}

// Address-sized uint.
function (mutable b: &Buf).addr() -> uint64 {
    when b.format.addrsize() is {
        1 => {
            return b.uint8() as uint64
        }
        2 => {
            return b.uint16() as uint64
        }
        4 => {
            return b.uint32() as uint64
        }
        8 => {
            return b.uint64()
        }
    }
    b.error("unknown address size")
    return 0
}

function (mutable b: &Buf).unit_length() -> (Offset, boolean) {
    let mutable length: Offset = 0
    let mutable dwarf64: boolean = false
    length = b.uint32() as Offset
    if length == 0xffffffff {
        dwarf64 = true
        length = b.uint64() as Offset
    } else if length >= 0xfffffff0 {
        b.error("unit length has reserved value")
    }
    return (length, dwarf64)
}

function (mutable b: &Buf).error(s: string) {
    if b.err == nil {
        b.data = nil
        b.err = DecodeError { name: b.name, offset: b.off, err: s }
    }
}

export struct DecodeError {
    export name: string,
    export offset: Offset,
    export err: string,
}

export function (e: DecodeError).error() -> string {
    return "decoding dwarf section " + e.name + " at offset 0x" + strconv::format_int(e.offset as int64, 16) + ": " + e.err
}

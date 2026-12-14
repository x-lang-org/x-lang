// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/objw/objw.go
module objw

import cmd.compile.internal.base
import cmd.compile.internal.bitvec
import cmd.compile.internal.types
import cmd.internal.obj
import encoding.binary

// uint8_val writes an unsigned byte v into s at offset off,
// and returns the next unused offset (i.e., off+1).
export function uint8_val(s: &obj::LSym, off: integer, v: uint8) -> integer {
    return uint_n(s, off, v as uint64, 1)
}

export function uint16_val(s: &obj::LSym, off: integer, v: uint16) -> integer {
    return uint_n(s, off, v as uint64, 2)
}

export function uint32_val(s: &obj::LSym, off: integer, v: uint32) -> integer {
    return uint_n(s, off, v as uint64, 4)
}

export function uintptr_val(s: &obj::LSym, off: integer, v: uint64) -> integer {
    return uint_n(s, off, v, types::ptr_size)
}

// uvarint writes a varint v into s at offset off,
// and returns the next unused offset.
export function uvarint(mutable s: &obj::LSym, off: integer, v: uint64) -> integer {
    let buf: [byte; binary::MAX_VARINT_LEN64] = ([byte; 10])::zero()
    let n = binary::put_uvarint(buf[..], v)
    return s.write_bytes(base::ctxt, off as int64, buf[..<n]) as integer
}

export function bool_val(s: &obj::LSym, off: integer, v: boolean) -> integer {
    let mutable w = 0
    if v {
        w = 1
    }
    return uint_n(s, off, w as uint64, 1)
}

// uint_n writes an unsigned integer v of size wid bytes into s at offset off,
// and returns the next unused offset.
export function uint_n(mutable s: &obj::LSym, off: integer, v: uint64, wid: integer) -> integer {
    if off & (wid - 1) != 0 {
        base::fatalf("duintxxLSym: misaligned: v=%d wid=%d off=%d", v, wid, off)
    }
    s.write_int(base::ctxt, off as int64, wid, v as int64)
    return off + wid
}

export function sym_ptr(mutable s: &obj::LSym, mutable off: integer, x: &obj::LSym, xoff: integer) -> integer {
    off = types::round_up(off as int64, types::ptr_size as int64) as integer
    s.write_addr(base::ctxt, off as int64, types::ptr_size, x, xoff as int64)
    off += types::ptr_size
    return off
}

export function sym_ptr_weak(mutable s: &obj::LSym, mutable off: integer, x: &obj::LSym, xoff: integer) -> integer {
    off = types::round_up(off as int64, types::ptr_size as int64) as integer
    s.write_weak_addr(base::ctxt, off as int64, types::ptr_size, x, xoff as int64)
    off += types::ptr_size
    return off
}

export function sym_ptr_off(mutable s: &obj::LSym, mutable off: integer, x: &obj::LSym) -> integer {
    s.write_off(base::ctxt, off as int64, x, 0)
    off += 4
    return off
}

export function sym_ptr_weak_off(mutable s: &obj::LSym, mutable off: integer, x: &obj::LSym) -> integer {
    s.write_weak_off(base::ctxt, off as int64, x, 0)
    off += 4
    return off
}

export function global(mutable s: &obj::LSym, width: int32, mutable flags: int16) {
    if flags & obj::LOCAL != 0 {
        s.attribute.set(obj::ATTR_LOCAL, true)
        flags &= ~obj::LOCAL
    }
    base::ctxt.globl(s, width as int64, flags as integer)
}

// bit_vec writes the contents of bv into s as sequence of bytes
// in little-endian order, and returns the next unused offset.
export function bit_vec(s: &obj::LSym, mutable off: integer, bv: bitvec::BitVec) -> integer {
    {
        let mutable j = 0
        while j as int32 < bv.n {
            let word = bv.b[j / 32]
            off = uint8_val(s, off, (word >> ((j as uint) % 32)) as uint8)
            j += 8
        }
    }
    return off
}

// Derived from Inferno utils/6l/obj.c and utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/span.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/internal/obj/data.go
module obj

import cmd.internal.objabi
import log
import math

// LSym.grow increases the length of s.P to lsiz.
export function (mutable s: &LSym).grow(lsiz: int64) {
    let siz = lsiz as integer
    if siz as int64 != lsiz {
        log::fatalf("LSym.Grow size %d too long", lsiz)
    }
    if s.p.length() >= siz {
        return
    }
    s.p = s.p.extend(([byte])::with_length(siz - s.p.length()))
}

// LSym.grow_cap increases the capacity of s.P to c.
export function (mutable s: &LSym).grow_cap(c: int64) {
    if s.p.capacity() as int64 >= c {
        return
    }
    if s.p == nil {
        s.p = ([byte])::with_capacity(c)
        return
    }
    let b = ([byte])::with_length_and_capacity(s.p.length(), c)
    b.copy_from(s.p)
    s.p = b
}

// LSym.prepwrite prepares to write data of size siz into s at offset off.
function (mutable s: &LSym).prepwrite(mutable ctxt: &Link, off: int64, siz: integer) {
    if off < 0 or siz < 0 or off >= 1 << 30 {
        ctxt.diag("prepwrite: bad off=%d siz=%d s=%v", off, siz, s)
    }
    when s.type is {
        objabi::SXXX | objabi::SBSS => {
            s.type = objabi::SDATA
        }
        objabi::SNOPTRBSS => {
            s.type = objabi::SNOPTRDATA
        }
        objabi::STLSBSS => {
            ctxt.diag("cannot supply data for %v var %v", s.type, s.name)
        }
    }
    s.set_fips_type(ctxt)
    let l = off + (siz as int64)
    s.grow(l)
    if l > s.size {
        s.size = l
    }
}

// LSym.write_float32 writes f into s at offset off.
export function (mutable s: &LSym).write_float32(ctxt: &Link, off: int64, f: float32) {
    s.prepwrite(ctxt, off, 4)
    ctxt.arch.arch.byte_order.put_uint32(s.p[off..], math::float32bits(f))
}

// LSym.write_float64 writes f into s at offset off.
export function (mutable s: &LSym).write_float64(ctxt: &Link, off: int64, f: float) {
    s.prepwrite(ctxt, off, 8)
    ctxt.arch.arch.byte_order.put_uint64(s.p[off..], math::float64bits(f))
}

// LSym.write_int writes an integer i of size siz into s at offset off.
export function (mutable s: &LSym).write_int(mutable ctxt: &Link, off: int64, siz: integer, i: int64) {
    s.prepwrite(ctxt, off, siz)
    when siz is {
        1 => {
            s.p[off] = i as byte
        }
        2 => {
            ctxt.arch.arch.byte_order.put_uint16(s.p[off..], i as uint16)
        }
        4 => {
            ctxt.arch.arch.byte_order.put_uint32(s.p[off..], i as uint32)
        }
        8 => {
            ctxt.arch.arch.byte_order.put_uint64(s.p[off..], i as uint64)
        }
        _ => {
            ctxt.diag("WriteInt: bad integer size: %d", siz)
        }
    }
}

function (mutable s: &LSym).write_addr_inner(mutable ctxt: &Link, off: int64, siz: integer, rsym: &LSym, roff: int64, rtype: objabi::RelocType) {
    if siz != ctxt.arch.arch.ptr_size and siz != 4 {
        ctxt.diag("WriteAddr: bad address size %d in %s", siz, s.name)
    }
    s.prepwrite(ctxt, off, siz)
    if off as int32 as int64 != off {
        ctxt.diag("WriteAddr: off overflow %d in %s", off, s.name)
    }
    s.add_rel(ctxt, Reloc { type: rtype, off: off as int32, siz: siz as uint8, sym: rsym, add: roff })
}

// LSym.write_addr writes an address of size siz into s at offset off.
// rsym and roff specify the relocation for the address.
export function (mutable s: &LSym).write_addr(ctxt: &Link, off: int64, siz: integer, rsym: &LSym, roff: int64) {
    s.write_addr_inner(ctxt, off, siz, rsym, roff, objabi::R_ADDR)
}

// LSym.write_weak_addr writes an address of size siz into s at offset off.
// rsym and roff specify the relocation for the address.
// This is a weak reference.
export function (mutable s: &LSym).write_weak_addr(ctxt: &Link, off: int64, siz: integer, rsym: &LSym, roff: int64) {
    s.write_addr_inner(ctxt, off, siz, rsym, roff, objabi::R_WEAKADDR)
}

// LSym.write_cu_relative_addr writes a pointer-sized address into s at offset off.
// rsym and roff specify the relocation for the address which will be
// resolved by the linker to an offset from the DW_AT_low_pc attribute of
// the DWARF Compile Unit of rsym.
export function (mutable s: &LSym).write_cu_relative_addr(ctxt: &Link, off: int64, rsym: &LSym, roff: int64) {
    s.write_addr_inner(ctxt, off, ctxt.arch.arch.ptr_size, rsym, roff, objabi::R_ADDRCUOFF)
}

// LSym.write_off writes a 4 byte offset to rsym+roff into s at offset off.
// After linking the 4 bytes stored at s+off will be
// rsym+roff-(start of section that s is in).
export function (mutable s: &LSym).write_off(mutable ctxt: &Link, off: int64, rsym: &LSym, roff: int64) {
    s.prepwrite(ctxt, off, 4)
    if off as int32 as int64 != off {
        ctxt.diag("WriteOff: off overflow %d in %s", off, s.name)
    }
    s.add_rel(ctxt, Reloc { type: objabi::R_ADDROFF, off: off as int32, siz: 4, sym: rsym, add: roff })
}

// LSym.write_weak_off writes a weak 4 byte offset to rsym+roff into s at offset off.
// After linking the 4 bytes stored at s+off will be
// rsym+roff-(start of section that s is in).
export function (mutable s: &LSym).write_weak_off(mutable ctxt: &Link, off: int64, rsym: &LSym, roff: int64) {
    s.prepwrite(ctxt, off, 4)
    if off as int32 as int64 != off {
        ctxt.diag("WriteWeakOff: off overflow %d in %s", off, s.name)
    }
    s.add_rel(ctxt, Reloc { type: objabi::R_WEAKADDROFF, off: off as int32, siz: 4, sym: rsym, add: roff })
}

// LSym.write_string writes a string of size siz into s at offset off.
export function (mutable s: &LSym).write_string(mutable ctxt: &Link, off: int64, siz: integer, str: string) {
    if siz < str.length() {
        ctxt.diag("WriteString: bad string size: %d < %d", siz, str.length())
    }
    s.prepwrite(ctxt, off, siz)
    s.p[off..<off + (siz as int64)].copy_from(str)
}

// LSym.write_bytes writes a slice of bytes into s at offset off.
export function (mutable s: &LSym).write_bytes(ctxt: &Link, off: int64, b: [byte]) -> int64 {
    s.prepwrite(ctxt, off, b.length())
    s.p[off..].copy_from(b)
    return off + (b.length() as int64)
}

// LSym.add_rel adds the relocation rel to s.
export function (mutable s: &LSym).add_rel(ctxt: &Link, rel: Reloc) {
    if s.type.is_fips() {
        s.check_fips_reloc(ctxt, rel)
    }
    s.r = s.r.appending(rel)
}

// LSym.write_dw_txt_addrx appends a zero blob of the proper size to s at off
// and attaches one of the various R_DWTXTADDR_U* relocations to the
// symbol. Here size is dependent on the total number of functions in
// the package (for more on why this is needed, consult the
// .debug_addr generation code in the linker).
export function (mutable s: &LSym).write_dw_txt_addrx(mutable ctxt: &Link, off: int64, rsym: &LSym, max_funcs: integer) {
    let (rtype, sz) = objabi::func_count_to_dw_txt_addr_flavor(max_funcs)
    s.prepwrite(ctxt, off, sz)
    if off as int32 as int64 != off {
        ctxt.diag("WriteDwTxtAddrx: off overflow %d in %s", off, s.name)
    }
    s.add_rel(ctxt, Reloc { type: rtype, off: off as int32, siz: sz as uint8, sym: rsym })
}

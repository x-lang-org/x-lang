// Inferno utils/5l/asm.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/5l/asm.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2016 The Go Authors. All rights reserved.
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

// Translated from go1.27.5 src/cmd/link/internal/mips/asm.go
module mips

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf

function gentext(ctxt: &ld::Link, ldr: &loader::Loader) {
    return
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    out.write32(sectoff as uint32)
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            if r.size != 4 {
                return false
            }
            out.write32((elf::R_MIPS_32 as uint32) | ((elfsym as uint32) << 8))
        }
        objabi::R_ADDRMIPS => {
            out.write32((elf::R_MIPS_LO16 as uint32) | ((elfsym as uint32) << 8))
        }
        objabi::R_ADDRMIPSU => {
            out.write32((elf::R_MIPS_HI16 as uint32) | ((elfsym as uint32) << 8))
        }
        objabi::R_ADDRMIPSTLS => {
            out.write32((elf::R_MIPS_TLS_TPREL_LO16 as uint32) | ((elfsym as uint32) << 8))
        }
        objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
            out.write32((elf::R_MIPS_26 as uint32) | ((elfsym as uint32) << 8))
        }
        _ => {
            return false
        }
    }
    return true
}

function elfsetupplt(ctxt: &ld::Link, ldr: &loader::Loader, plt: &loader::SymbolBuilder, gotplt: &loader::SymbolBuilder, dynamic: loader::Sym) {
    return
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
}

function applyrel(arch: &sys::Arch, ldr: &loader::Loader, rt: objabi::RelocType, off: int32, s: loader::Sym, val: int64, t: int64) -> int64 {
    let o = val as uint32
    when rt is {
        objabi::R_ADDRMIPS | objabi::R_ADDRMIPSTLS => {
            return ((o & 0xffff0000) | ((t as uint32) & 0xffff)) as int64
        }
        objabi::R_ADDRMIPSU => {
            return ((o & 0xffff0000) | ((((t + (1 << 15)) >> 16) as uint32) & 0xffff)) as int64
        }
        objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
            return ((o & 0xfc000000) | (((t >> 2) as uint32) & ~(0xfc000000 as uint32))) as int64
        }
        _ => {
            return val
        }
    }
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, val: int64) -> (int64, integer, boolean) {
    let rs = r.sym()
    if target.is_external() {
        when r.type() is {
            objabi::R_ADDRMIPS | objabi::R_ADDRMIPSU => {
                let (_, off) = ld::fold_sub_symbol_offset(ldr, rs)
                let xadd = r.reloc.add() + off
                return (applyrel(target.arch, ldr, r.type(), r.reloc.off(), s, val, xadd), 1, true)
            }
            objabi::R_ADDRMIPSTLS | objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
                return (applyrel(target.arch, ldr, r.type(), r.reloc.off(), s, val, r.reloc.add()), 1, true)
            }
            _ => {
                return (val, 0, false)
            }
        }
    }
    const IS_OK = true
    const NO_EXT_RELOC = 0
    {
        let rt = r.type()
        when rt is {
            objabi::R_ADDRMIPS | objabi::R_ADDRMIPSU => {
                let t = ldr.sym_value(rs) + r.reloc.add()
                return (applyrel(target.arch, ldr, rt, r.reloc.off(), s, val, t), NO_EXT_RELOC, IS_OK)
            }
            objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
                let t = ldr.sym_value(rs) + r.reloc.add()
                if t & 3 != 0 {
                    ldr.errorf(s, "direct call is not aligned: %s %x", ldr.sym_name(rs), t)
                }
                if (ldr.sym_value(s) + (r.reloc.off() as int64) + 4) & 0xf0000000 != t & 0xf0000000 {
                    ldr.errorf(s, "direct call too far: %s %x", ldr.sym_name(rs), t)
                }
                return (applyrel(target.arch, ldr, rt, r.reloc.off(), s, val, t), NO_EXT_RELOC, IS_OK)
            }
            objabi::R_ADDRMIPSTLS => {
                let t = ldr.sym_value(rs) + r.reloc.add() - 0x7000
                if t < -32768 or t >= 32678 {
                    ldr.errorf(s, "TLS offset out of range %d", t)
                }
                return (applyrel(target.arch, ldr, rt, r.reloc.off(), s, val, t), NO_EXT_RELOC, IS_OK)
            }
        }
    }
    return (val, 0, false)
}

function archrelocvariant(_: &ld::Target, _: &loader::Loader, _: loader::Reloc, _: sym::RelocVariant, _: loader::Sym, _: int64, _: [byte]) -> int64 {
    return -1
}

function extreloc(target: &ld::Target, ldr: &loader::Loader, r: loader::Reloc, s: loader::Sym) -> (loader::ExtReloc, boolean) {
    when r.type() is {
        objabi::R_ADDRMIPS | objabi::R_ADDRMIPSU => {
            return (ld::extreloc_via_outer_sym(ldr, r, s), true)
        }
        objabi::R_ADDRMIPSTLS | objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
            return (ld::extreloc_simple(ldr, r), true)
        }
    }
    return (loader::ExtReloc {}, false)
}

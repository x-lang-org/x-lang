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

// Translated from go1.27.5 src/cmd/link/internal/mips64/asm.go
module mips64

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf

// dt_offsets contains offsets for entries within the .dynamic section.
// These are used to fix up symbol values once they are known.
let mutable dt_offsets: {elf::DynTag: int64} = nil

// dyn_sym_count contains the number of entries in the .dynsym section.
// This is used to populate the DT_MIPS_SYMTABNO entry in the .dynamic
// section.
let mutable dyn_sym_count: uint64 = 0

// got_local_count contains the number of local global offset table
// entries. This is used to populate the DT_MIPS_LOCAL_GOTNO entry in
// the .dynamic section.
let mutable got_local_count: uint64 = 0

// got_sym_index contains the index of the first dynamic symbol table
// entry that corresponds to an entry in the global offset table.
// This is used to populate the DT_MIPS_GOTSYM entry in the .dynamic
// section.
let mutable got_sym_index: uint64 = 0

function gentext(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    if *ld::flag_d or ctxt.target.is_external() {
        return
    }
    let mutable dynamic = ldr.make_symbol_updater(ctxt.arch_syms.dynamic)
    ld::elfwritedynent(ctxt.target.arch, dynamic, elf::DT_MIPS_RLD_VERSION, 1)
    ld::elfwritedynent(ctxt.target.arch, dynamic, elf::DT_MIPS_BASE_ADDRESS, 0)
    if got_local_count == 0 {
        ctxt.errorf(0, "internal error: elfsetupplt has not been called")
    }
    ld::elfwritedynent(ctxt.target.arch, dynamic, elf::DT_MIPS_LOCAL_GOTNO, got_local_count)
    let dts: [elf::DynTag] = [elf::DT_MIPS_SYMTABNO, elf::DT_MIPS_GOTSYM]
    dt_offsets = ({elf::DynTag: int64})::new()
    for dt in dts {
        ld::elfwritedynent(ctxt.target.arch, dynamic, dt, 0)
        dt_offsets[dt] = dynamic.size() - 8
    }
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    if r.type() >= objabi::ELF_RELOC_OFFSET {
        ldr.errorf(s, "unexpected relocation type %d (%s)", r.type(), sym::reloc_name(target.arch, r.type()))
        return false
    }
    when r.type() is {
        objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
            if targ_type != sym::SDYNIMPORT {
                return true
            }
            if target.is_external() {
                return true
            }
            if r.reloc.add() != 0 {
                ldr.errorf(s, "PLT call with non-zero addend (%v)", r.reloc.add())
            }
            addpltsym(target, ldr, syms, targ)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_sym(r_idx, syms.plt)
            su.set_reloc_add(r_idx, ldr.sym_plt(targ) as int64)
            return true
        }
    }
    return false
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    out.write64(sectoff as uint64)
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    out.write32(elfsym as uint32)
    out.write8(0)
    out.write8(0)
    out.write8(0)
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            when r.size is {
                4 => {
                    out.write8(elf::R_MIPS_32 as uint8)
                }
                8 => {
                    out.write8(elf::R_MIPS_64 as uint8)
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_ADDRMIPS => {
            out.write8(elf::R_MIPS_LO16 as uint8)
        }
        objabi::R_ADDRMIPSU => {
            out.write8(elf::R_MIPS_HI16 as uint8)
        }
        objabi::R_ADDRMIPSTLS => {
            out.write8(elf::R_MIPS_TLS_TPREL_LO16 as uint8)
        }
        objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
            out.write8(elf::R_MIPS_26 as uint8)
        }
        _ => {
            return false
        }
    }
    out.write64(r.xadd as uint64)
    return true
}

function elfsetupplt(mutable ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable gotplt: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() != 0 {
        return
    }
    plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_ADDRMIPSU, 4)
    plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x3c0e0000)
    plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_ADDRMIPS, 4)
    plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0xddd90000)
    plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_ADDRMIPS, 4)
    plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x25ce0000)
    plt.add_uint32(ctxt.target.arch, 0x030ec023)
    plt.add_uint32(ctxt.target.arch, 0x03e07825)
    plt.add_uint32(ctxt.target.arch, 0x0018c0c2)
    plt.add_uint32(ctxt.target.arch, 0x0320f809)
    plt.add_uint32(ctxt.target.arch, 0x2718fffe)
    if gotplt.size() != 0 {
        ctxt.errorf(gotplt.sym(), "got.plt is not empty")
    }
    gotplt.add_uint32(ctxt.target.arch, 0)
    gotplt.add_uint32(ctxt.target.arch, 0)
    got_local_count += 1
    gotplt.add_uint32(ctxt.target.arch, 0)
    gotplt.add_uint32(ctxt.target.arch, 0)
    got_local_count += 1
}

function addpltsym(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    let mutable dynamic = ldr.make_symbol_updater(syms.dynamic)
    const DYN_SYM_ENTRY_SIZE = 20
    if got_sym_index == 0 {
        got_sym_index = (ldr.sym_size(syms.dyn_sym) / DYN_SYM_ENTRY_SIZE) as uint64
        dynamic.set_uint(target.arch, dt_offsets[elf::DT_MIPS_GOTSYM], got_sym_index)
    }
    if dyn_sym_count == 0 {
        dyn_sym_count = (ldr.sym_size(syms.dyn_sym) / DYN_SYM_ENTRY_SIZE) as uint64
    }
    ld::adddynsym(ldr, target, syms, s)
    dyn_sym_count += 1
    if not target.is_elf() {
        ldr.errorf(s, "addpltsym: unsupported binary format")
    }
    let mutable plt = ldr.make_symbol_updater(syms.plt)
    let mutable gotplt = ldr.make_symbol_updater(syms.gotplt)
    if plt.size() == 0 {
        panic("plt is not set up")
    }
    plt.add_sym_ref(target.arch, gotplt.sym(), gotplt.size(), objabi::R_ADDRMIPSU, 4)
    plt.set_uint32(target.arch, plt.size() - 4, 0x3c0f0000)
    plt.add_sym_ref(target.arch, gotplt.sym(), gotplt.size(), objabi::R_ADDRMIPS, 4)
    plt.set_uint32(target.arch, plt.size() - 4, 0xddf90000)
    plt.add_uint32(target.arch, 0x03200008)
    plt.add_sym_ref(target.arch, gotplt.sym(), gotplt.size(), objabi::R_ADDRMIPS, 4)
    plt.set_uint32(target.arch, plt.size() - 4, 0x65f80000)
    gotplt.add_addr_plus(target.arch, plt.sym(), 0)
    ldr.set_plt(s, (plt.size() - 16) as int32)
    dynamic.set_uint(target.arch, dt_offsets[elf::DT_MIPS_SYMTABNO], dyn_sym_count)
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, val: int64) -> (int64, integer, boolean) {
    if target.is_external() {
        when r.type() is {
            objabi::R_ADDRMIPS | objabi::R_ADDRMIPSU | objabi::R_ADDRMIPSTLS | objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
                return (val, 1, true)
            }
            _ => {
                return (val, 0, false)
            }
        }
    }
    const IS_OK = true
    const NO_EXT_RELOC = 0
    let rs = r.sym()
    when r.type() is {
        objabi::R_ADDRMIPS | objabi::R_ADDRMIPSU => {
            let t = ldr.sym_value(rs) + r.reloc.add()
            if r.type() == objabi::R_ADDRMIPS {
                return ((val & 0xffff0000) | (t & 0xffff), NO_EXT_RELOC, IS_OK)
            }
            return ((val & 0xffff0000) | (((t + (1 << 15)) >> 16) & 0xffff), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_ADDRMIPSTLS => {
            let t = ldr.sym_value(rs) + r.reloc.add() - 0x7000
            if t < -32768 or t >= 32678 {
                ldr.errorf(s, "TLS offset out of range %d", t)
            }
            return ((val & 0xffff0000) | (t & 0xffff), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
            let t = ldr.sym_value(rs) + r.reloc.add()
            return ((val & 0xfc000000) | ((t >> 2) & ~0xfc000000), NO_EXT_RELOC, IS_OK)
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

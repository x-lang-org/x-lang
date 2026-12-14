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

// Translated from go1.27.5 src/cmd/link/internal/arm/asm.go
module arm

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import fmt
import log

function gentext(ctxt: &ld::Link, ldr: &loader::Loader) {
    let (mutable initfunc, addmoduledata) = ld::prepare_addmoduledata(ctxt)
    if initfunc == nil {
        return
    }
    let o = function(op: uint32) {
        initfunc.add_uint32(ctxt.target.arch, op)
    }
    o(0xe59f0004)
    o(0xe08f0000)
    o(0xeafffffe)
    let (mutable rel, _) = initfunc.add_rel(objabi::R_CALLARM)
    rel.reloc.set_off(8)
    rel.reloc.set_siz(4)
    rel.set_sym(addmoduledata)
    rel.reloc.set_add(0xeafffffe)
    o(0x00000000)
    let (mutable rel2, _) = initfunc.add_rel(objabi::R_PCREL)
    rel2.reloc.set_off(12)
    rel2.reloc.set_siz(4)
    rel2.set_sym(ctxt.moduledata)
    rel2.reloc.set_add(4)
}

// Preserve highest 8 bits of a, and do addition to lower 24-bit
// of a and b; used to adjust ARM branch instruction's target.
function braddoff(a: int32, b: int32) -> int32 {
    return (((a as uint32) & 0xff000000) | (0x00ffffff & ((a + b) as uint32))) as int32
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_PLT32 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLARM)
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, braddoff(r.reloc.add() as int32, ldr.sym_plt(targ) / 4) as int64)
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_THM_PC22 as objabi::RelocType) => {
            ld::exitf("R_ARM_THM_CALL, are you using -marm?")
            return false
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_GOT32 as objabi::RelocType) => {
            if targ_type != sym::SDYNIMPORT {
                addgotsyminternal(target, ldr, syms, targ)
            } else {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_ARM_GLOB_DAT as uint32)
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CONST)
            su.set_reloc_sym(r_idx, 0)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_GOT_PREL as objabi::RelocType) => {
            if targ_type != sym::SDYNIMPORT {
                addgotsyminternal(target, ldr, syms, targ)
            } else {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_ARM_GLOB_DAT as uint32)
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + 4 + (ldr.sym_got(targ) as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_GOTOFF as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_GOTOFF)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_GOTPC as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + 4)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_CALL as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLARM)
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, braddoff(r.reloc.add() as int32, ldr.sym_plt(targ) / 4) as int64)
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_REL32 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + 4)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_ABS32 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_ARM_ABS32 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_PC24 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_ARM_JUMP24 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLARM)
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, braddoff(r.reloc.add() as int32, ldr.sym_plt(targ) / 4) as int64)
            }
            return true
        }
        _ => {
            if r.type() >= objabi::ELF_RELOC_OFFSET {
                ldr.errorf(s, "unexpected relocation type %d (%s)", r.type(), sym::reloc_name(target.arch, r.type()))
                return false
            }
        }
    }
    if targ_type != sym::SDYNIMPORT {
        return true
    }
    let mutable relocs = ldr.relocs(s)
    r = relocs.at(r_idx)
    when r.type() is {
        objabi::R_CALLARM => {
            if target.is_external() {
                return true
            }
            addpltsym(target, ldr, syms, targ)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_sym(r_idx, syms.plt)
            su.set_reloc_add(r_idx, braddoff(r.reloc.add() as int32, ldr.sym_plt(targ) / 4) as int64)
            return true
        }
        objabi::R_ADDR => {
            if not ldr.sym_type(s).is_data() {
                break
            }
            if target.is_elf_inner() {
                ld::adddynsym(ldr, target, syms, targ)
                let mutable rel = ldr.make_symbol_updater(syms.rel)
                rel.add_addr_plus(target.arch, s, r.reloc.off() as int64)
                rel.add_uint32(target.arch, elf::r_info32(ldr.sym_dynid(targ) as uint32, elf::R_ARM_GLOB_DAT as uint32))
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_CONST)
                su.set_reloc_sym(r_idx, 0)
                return true
            }
        }
        objabi::R_GOTPCREL => {
            if target.is_external() {
                return true
            }
            if targ_type != sym::SDYNIMPORT {
                ldr.errorf(s, "R_GOTPCREL target is not SDYNIMPORT symbol: %v", ldr.sym_name(targ))
            }
            ld::add_got_sym(target, ldr, syms, targ, elf::R_ARM_GLOB_DAT as uint32)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
    }
    return false
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    out.write32(sectoff as uint32)
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    let siz = r.size
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            if siz == 4 {
                out.write32((elf::R_ARM_ABS32 as uint32) | ((elfsym as uint32) << 8))
            } else {
                return false
            }
        }
        objabi::R_PCREL => {
            if siz == 4 {
                out.write32((elf::R_ARM_REL32 as uint32) | ((elfsym as uint32) << 8))
            } else {
                return false
            }
        }
        objabi::R_CALLARM => {
            if siz == 4 {
                let mutable relocs = ldr.relocs(s)
                let mutable r = relocs.at(ri)
                if r.reloc.add() & 0xff000000 == 0xeb000000 {
                    out.write32((elf::R_ARM_CALL as uint32) | ((elfsym as uint32) << 8))
                } else {
                    out.write32((elf::R_ARM_JUMP24 as uint32) | ((elfsym as uint32) << 8))
                }
            } else {
                return false
            }
        }
        objabi::R_TLS_LE => {
            out.write32((elf::R_ARM_TLS_LE32 as uint32) | ((elfsym as uint32) << 8))
        }
        objabi::R_TLS_IE => {
            out.write32((elf::R_ARM_TLS_IE32 as uint32) | ((elfsym as uint32) << 8))
        }
        objabi::R_GOTPCREL => {
            if siz == 4 {
                out.write32((elf::R_ARM_GOT_PREL as uint32) | ((elfsym as uint32) << 8))
            } else {
                return false
            }
        }
        _ => {
            return false
        }
    }
    return true
}

function elfsetupplt(ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable got: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() == 0 {
        plt.add_uint32(ctxt.target.arch, 0xe52de004)
        plt.add_uint32(ctxt.target.arch, 0xe59fe004)
        plt.add_uint32(ctxt.target.arch, 0xe08fe00e)
        plt.add_uint32(ctxt.target.arch, 0xe5bef008)
        plt.add_pc_rel_plus(ctxt.target.arch, got.sym(), 4)
        got.add_uint32(ctxt.target.arch, 0)
        got.add_uint32(ctxt.target.arch, 0)
        got.add_uint32(ctxt.target.arch, 0)
    }
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
}

function pereloc1(arch: &sys::Arch, out: &ld::OutBuf, ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, sectoff: int64) -> boolean {
    return false
}

// sign extend a 24-bit integer.
function signext24(x: int64) -> int32 {
    return ((x as int32) << 8) >> 8
}

// encode an immediate in ARM's imm12 format. copied from ../../../internal/obj/arm/asm5.go
function immrot(mutable v: uint32) -> uint32 {
    {
        let mutable i = 0
        while i < 16 {
            if v & ~(0xff as uint32) == 0 {
                return ((i << 8) as uint32) | v | (1 << 25)
            }
            v = (v << 2) | (v >> 30)
            i += 1
        }
    }
    return 0
}

// Convert the direct jump relocation r to refer to a trampoline if the target is too far.
function trampoline(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, ri: integer, rs: loader::Sym, s: loader::Sym) {
    let mutable relocs = ldr.relocs(s)
    let mutable r = relocs.at(ri)
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_ARM_CALL as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_ARM_PC24 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_ARM_JUMP24 as objabi::RelocType) => {
            let mutable t: int64 = 0
            if ldr.sym_value(rs) != 0 {
                if ctxt.target.is_external() {
                    t = (ldr.sym_value(rs) - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
                } else {
                    t = (ldr.sym_value(rs) + ((signext24(r.reloc.add() & 0xffffff) * 4) as int64) - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
                }
            }
            if t > 0x7fffff or t <= -0x800000 or ldr.sym_value(rs) == 0 or (*ld::flag_debug_tramp > 1 and ldr.sym_pkg(s) != ldr.sym_pkg(rs)) {
                let offset = (signext24(r.reloc.add() & 0xffffff) + 2) * 4
                let mutable tramp: loader::Sym = 0
                {
                    let mutable i = 0
                    loop {
                        let o_name = ldr.sym_name(rs)
                        let name = o_name + fmt::sprintf("%+d-tramp%d", offset, i)
                        tramp = ldr.lookup_or_create_sym(name, ldr.sym_version(rs))
                        ldr.set_attr_reachable(tramp, true)
                        if ldr.sym_type(tramp) == sym::SDYNIMPORT {
                            i += 1
                            continue
                        }
                        if o_name == "runtime.deferreturn" {
                            ldr.set_is_defer_return_tramp(tramp, true)
                        }
                        if ldr.sym_value(tramp) == 0 {
                            break
                        }
                        t = (ldr.sym_value(tramp) - 8 - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
                        if t >= -0x800000 and t < 0x7fffff {
                            break
                        }
                        i += 1
                    }
                }
                if ldr.sym_type(tramp) == 0 {
                    let trampb = ldr.make_symbol_updater(tramp)
                    ctxt.add_tramp(trampb, ldr.sym_type(s))
                    if ctxt.dynlinking_go() or ldr.sym_type(rs) == sym::SDYNIMPORT {
                        if immrot(offset as uint32) == 0 {
                            ctxt.errorf(s, "odd offset in dynlink direct call: %v+%d", ldr.sym_name(rs), offset)
                        }
                        gentrampdyn(ctxt.target.arch, trampb, rs, offset as int64)
                    } else if ctxt.target.build_mode == ld::BUILD_MODE_C_ARCHIVE or ctxt.target.build_mode == ld::BUILD_MODE_C_SHARED or ctxt.target.build_mode == ld::BUILD_MODE_PIE {
                        gentramppic(ctxt.target.arch, trampb, rs, offset as int64)
                    } else {
                        gentramp(ctxt.target.arch, ctxt.target.link_mode, ldr, trampb, rs, offset as int64)
                    }
                }
                let mutable sb = ldr.make_symbol_updater(s)
                let mutable relocs = sb.relocs()
                let mutable r = relocs.at(ri)
                r.set_sym(tramp)
                r.reloc.set_add((r.reloc.add() & 0xff000000) | 0xfffffe)
            }
        }
        objabi::R_CALLARM => {
            let mutable t: int64 = 0
            if ldr.sym_value(rs) != 0 {
                if ctxt.target.is_external() {
                    t = (ldr.sym_value(rs) - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
                } else {
                    t = (ldr.sym_value(rs) + ((signext24(r.reloc.add() & 0xffffff) * 4) as int64) - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
                }
            }
            if t > 0x7fffff or t <= -0x800000 or ldr.sym_value(rs) == 0 or (*ld::flag_debug_tramp > 1 and ldr.sym_pkg(s) != ldr.sym_pkg(rs)) {
                let offset = (signext24(r.reloc.add() & 0xffffff) + 2) * 4
                let mutable tramp: loader::Sym = 0
                {
                    let mutable i = 0
                    loop {
                        let o_name = ldr.sym_name(rs)
                        let name = o_name + fmt::sprintf("%+d-tramp%d", offset, i)
                        tramp = ldr.lookup_or_create_sym(name, ldr.sym_version(rs))
                        ldr.set_attr_reachable(tramp, true)
                        if ldr.sym_type(tramp) == sym::SDYNIMPORT {
                            i += 1
                            continue
                        }
                        if o_name == "runtime.deferreturn" {
                            ldr.set_is_defer_return_tramp(tramp, true)
                        }
                        if ldr.sym_value(tramp) == 0 {
                            break
                        }
                        t = (ldr.sym_value(tramp) - 8 - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
                        if t >= -0x800000 and t < 0x7fffff {
                            break
                        }
                        i += 1
                    }
                }
                if ldr.sym_type(tramp) == 0 {
                    let trampb = ldr.make_symbol_updater(tramp)
                    ctxt.add_tramp(trampb, ldr.sym_type(s))
                    if ctxt.dynlinking_go() or ldr.sym_type(rs) == sym::SDYNIMPORT {
                        if immrot(offset as uint32) == 0 {
                            ctxt.errorf(s, "odd offset in dynlink direct call: %v+%d", ldr.sym_name(rs), offset)
                        }
                        gentrampdyn(ctxt.target.arch, trampb, rs, offset as int64)
                    } else if ctxt.target.build_mode == ld::BUILD_MODE_C_ARCHIVE or ctxt.target.build_mode == ld::BUILD_MODE_C_SHARED or ctxt.target.build_mode == ld::BUILD_MODE_PIE {
                        gentramppic(ctxt.target.arch, trampb, rs, offset as int64)
                    } else {
                        gentramp(ctxt.target.arch, ctxt.target.link_mode, ldr, trampb, rs, offset as int64)
                    }
                }
                let mutable sb = ldr.make_symbol_updater(s)
                let mutable relocs = sb.relocs()
                let mutable r = relocs.at(ri)
                r.set_sym(tramp)
                r.reloc.set_add((r.reloc.add() & 0xff000000) | 0xfffffe)
            }
        }
        _ => {
            ctxt.errorf(s, "trampoline called with non-jump reloc: %d (%s)", r.type(), sym::reloc_name(ctxt.target.arch, r.type()))
        }
    }
}

// generate a trampoline to target+offset.
function gentramp(arch: &sys::Arch, linkmode: ld::LinkMode, mutable ldr: &loader::Loader, mutable tramp: &loader::SymbolBuilder, target: loader::Sym, offset: int64) {
    tramp.set_size(12)
    let p = ([byte])::with_length(tramp.size())
    let t = ldr.sym_value(target) + offset
    let o1 = (0xe5900000 | (12 << 12) | (15 << 16)) as uint32
    let o2 = (0xe12fff10 | 12) as uint32
    let o3 = t as uint32
    arch.byte_order.put_uint32(p, o1)
    arch.byte_order.put_uint32(p[4..], o2)
    arch.byte_order.put_uint32(p[8..], o3)
    tramp.set_data(p)
    if linkmode == ld::LINK_EXTERNAL or ldr.sym_value(target) == 0 {
        let (mutable r, _) = tramp.add_rel(objabi::R_ADDR)
        r.reloc.set_off(8)
        r.reloc.set_siz(4)
        r.set_sym(target)
        r.reloc.set_add(offset)
    }
}

// generate a trampoline to target+offset in position independent code.
function gentramppic(arch: &sys::Arch, mutable tramp: &loader::SymbolBuilder, target: loader::Sym, offset: int64) {
    tramp.set_size(16)
    let p = ([byte])::with_length(tramp.size())
    let o1 = (0xe5900000 | (12 << 12) | (15 << 16) | 4) as uint32
    let o2 = (0xe0800000 | (12 << 12) | (15 << 16) | 12) as uint32
    let o3 = (0xe12fff10 | 12) as uint32
    let o4 = 0 as uint32
    arch.byte_order.put_uint32(p, o1)
    arch.byte_order.put_uint32(p[4..], o2)
    arch.byte_order.put_uint32(p[8..], o3)
    arch.byte_order.put_uint32(p[12..], o4)
    tramp.set_data(p)
    let (mutable r, _) = tramp.add_rel(objabi::R_PCREL)
    r.reloc.set_off(12)
    r.reloc.set_siz(4)
    r.set_sym(target)
    r.reloc.set_add(offset + 4)
}

// generate a trampoline to target+offset in dynlink mode (using GOT).
function gentrampdyn(arch: &sys::Arch, mutable tramp: &loader::SymbolBuilder, target: loader::Sym, offset: int64) {
    tramp.set_size(20)
    let mutable o1 = (0xe5900000 | (12 << 12) | (15 << 16) | 8) as uint32
    let o2 = (0xe0800000 | (12 << 12) | (15 << 16) | 12) as uint32
    let o3 = (0xe5900000 | (12 << 12) | (12 << 16)) as uint32
    let mutable o4 = (0xe12fff10 | 12) as uint32
    let mutable o5 = 0 as uint32
    let mutable o6 = 0 as uint32
    if offset != 0 {
        tramp.set_size(24)
        o6 = o5
        o5 = o4
        o4 = 0xe2800000 | (12 << 12) | (12 << 16) | immrot(offset as uint32)
        o1 = (0xe5900000 | (12 << 12) | (15 << 16) | 12) as uint32
    }
    let p = ([byte])::with_length(tramp.size())
    arch.byte_order.put_uint32(p, o1)
    arch.byte_order.put_uint32(p[4..], o2)
    arch.byte_order.put_uint32(p[8..], o3)
    arch.byte_order.put_uint32(p[12..], o4)
    arch.byte_order.put_uint32(p[16..], o5)
    if offset != 0 {
        arch.byte_order.put_uint32(p[20..], o6)
    }
    tramp.set_data(p)
    let (mutable r, _) = tramp.add_rel(objabi::R_GOTPCREL)
    r.reloc.set_off(16)
    r.reloc.set_siz(4)
    r.set_sym(target)
    r.reloc.set_add(8)
    if offset != 0 {
        r.reloc.set_off(20)
        r.reloc.set_add(12)
    }
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, val: int64) -> (int64, integer, boolean) {
    let rs = r.sym()
    if target.is_external() {
        when r.type() is {
            objabi::R_CALLARM => {
                let (_, off) = ld::fold_sub_symbol_offset(ldr, rs)
                let xadd = (signext24(r.reloc.add() & 0xffffff) as int64) * 4 + off
                if xadd / 4 > 0x7fffff or xadd / 4 < -0x800000 {
                    ldr.errorf(s, "direct call too far %d", xadd / 4)
                }
                return (braddoff((0xff000000 & (r.reloc.add() as uint32)) as int32, (0xffffff & ((xadd / 4) as uint32)) as int32) as int64, 1, true)
            }
        }
        return (-1, 0, false)
    }
    const IS_OK = true
    const NO_EXT_RELOC = 0
    when r.type() is {
        objabi::R_PLT0 => {
            if ldr.sym_value(syms.gotplt) < ldr.sym_value(syms.plt) {
                ldr.errorf(s, ".got.plt should be placed after .plt section.")
            }
            return (0xe28fc600 + (0xff & (((ldr.sym_value(rs) - (ldr.sym_value(syms.plt) + (r.reloc.off() as int64)) + r.reloc.add()) as uint32 as int64) >> 20)), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_PLT1 => {
            return (0xe28cca00 + (0xff & (((ldr.sym_value(rs) - (ldr.sym_value(syms.plt) + (r.reloc.off() as int64)) + r.reloc.add() + 4) as uint32 as int64) >> 12)), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_PLT2 => {
            return (0xe5bcf000 + (0xfff & ((ldr.sym_value(rs) - (ldr.sym_value(syms.plt) + (r.reloc.off() as int64)) + r.reloc.add() + 8) as uint32 as int64)), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_CALLARM => {
            let t = (ldr.sym_value(rs) + ((signext24(r.reloc.add() & 0xffffff) * 4) as int64) - (ldr.sym_value(s) + (r.reloc.off() as int64))) / 4
            if t > 0x7fffff or t < -0x800000 {
                ldr.errorf(s, "direct call too far: %s %x", ldr.sym_name(rs), t)
            }
            return (braddoff((0xff000000 & (r.reloc.add() as uint32)) as int32, (0xffffff & t) as int32) as int64, NO_EXT_RELOC, IS_OK)
        }
    }
    return (val, 0, false)
}

function archrelocvariant(_: &ld::Target, _: &loader::Loader, _: loader::Reloc, _: sym::RelocVariant, _: loader::Sym, _: int64, _: [byte]) -> int64 {
    log::fatalf("unexpected relocation variant")
    return -1
}

function extreloc(target: &ld::Target, mutable ldr: &loader::Loader, mutable r: loader::Reloc, s: loader::Sym) -> (loader::ExtReloc, boolean) {
    let rs = r.sym()
    let mutable rr = loader::ExtReloc {}
    when r.type() is {
        objabi::R_CALLARM => {
            let (rs, off) = ld::fold_sub_symbol_offset(ldr, rs)
            rr.xadd = (signext24(r.reloc.add() & 0xffffff) as int64) * 4 + off
            let rst = ldr.sym_type(rs)
            if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and rst != sym::SUNDEFEXT and ldr.sym_sect(rs) == nil {
                ldr.errorf(s, "missing section for %s", ldr.sym_name(rs))
            }
            rr.xsym = rs
            rr.type = r.type()
            rr.size = r.reloc.siz()
            return (rr, true)
        }
    }
    return (rr, false)
}

function addpltreloc(mutable ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable got: &loader::SymbolBuilder, s: loader::Sym, typ: objabi::RelocType) {
    let (mutable r, _) = plt.add_rel(typ)
    r.set_sym(got.sym())
    r.reloc.set_off(plt.size() as int32)
    r.reloc.set_siz(4)
    r.reloc.set_add((ldr.sym_got(s) as int64) - 8)
    plt.set_reachable(true)
    plt.set_size(plt.size() + 4)
    plt.grow(plt.size())
}

function addpltsym(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    ld::adddynsym(ldr, target, syms, s)
    if target.is_elf_inner() {
        let mutable plt = ldr.make_symbol_updater(syms.plt)
        let mutable got = ldr.make_symbol_updater(syms.gotplt)
        let mutable rel = ldr.make_symbol_updater(syms.rel_plt)
        if plt.size() == 0 {
            panic("plt is not set up")
        }
        ldr.set_got(s, got.size() as int32)
        got.add_addr_plus(target.arch, plt.sym(), 0)
        ldr.set_plt(s, plt.size() as int32)
        addpltreloc(ldr, plt, got, s, objabi::R_PLT0)
        addpltreloc(ldr, plt, got, s, objabi::R_PLT1)
        addpltreloc(ldr, plt, got, s, objabi::R_PLT2)
        rel.add_addr_plus(target.arch, got.sym(), ldr.sym_got(s) as int64)
        rel.add_uint32(target.arch, elf::r_info32(ldr.sym_dynid(s) as uint32, elf::R_ARM_JUMP_SLOT as uint32))
    } else {
        ldr.errorf(s, "addpltsym: unsupported binary format")
    }
}

function addgotsyminternal(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_got(s) >= 0 {
        return
    }
    let mutable got = ldr.make_symbol_updater(syms.got)
    ldr.set_got(s, got.size() as int32)
    got.add_addr_plus(target.arch, s, 0)
    if target.is_elf_inner() {
    } else {
        ldr.errorf(s, "addgotsyminternal: unsupported binary format")
    }
}

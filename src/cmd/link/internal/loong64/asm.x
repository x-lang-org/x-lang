// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/link/internal/loong64/asm.x
module loong64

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
    o(0x1a000004)
    let (mutable rel, _) = initfunc.add_rel(objabi::R_LOONG64_ADDR_HI)
    rel.reloc.set_off(0)
    rel.reloc.set_siz(4)
    rel.set_sym(ctxt.moduledata)
    o(0x02c00084)
    let (mutable rel2, _) = initfunc.add_rel(objabi::R_LOONG64_ADDR_LO)
    rel2.reloc.set_off(4)
    rel2.reloc.set_siz(4)
    rel2.set_sym(ctxt.moduledata)
    o(0x50000000)
    let (mutable rel3, _) = initfunc.add_rel(objabi::R_CALLLOONG64)
    rel3.reloc.set_off(8)
    rel3.reloc.set_siz(4)
    rel3.set_sym(addmoduledata)
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_64 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_LARCH_64 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            if target.is_pie() and target.is_internal() {
                break
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_B26 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_CALL36 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in callloong64", ldr.sym_name(targ))
            }
            let mutable reloc_type = objabi::R_CALLLOONG64
            if r.type() == objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_CALL36 as objabi::RelocType) {
                reloc_type = objabi::R_LOONG64_CALL36
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, reloc_type)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_GOT_PC_HI20 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_GOT_PC_LO12 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_GOT64_PC_HI12 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_GOT64_PC_LO20 as objabi::RelocType) => {
            if targ_type != sym::SDYNIMPORT {
            }
            ld::add_got_sym(target, ldr, syms, targ, elf::R_LARCH_64 as uint32)
            let mutable su = ldr.make_symbol_updater(s)
            let mutable reloc_type: objabi::RelocType = 0
            when r.type() - objabi::ELF_RELOC_OFFSET is {
                (elf::R_LARCH_GOT_PC_HI20 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR_HI
                }
                (elf::R_LARCH_GOT_PC_LO12 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR_LO
                }
                (elf::R_LARCH_GOT64_PC_HI12 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR64_HI
                }
                (elf::R_LARCH_GOT64_PC_LO20 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR64_LO
                }
            }
            su.set_reloc_type(r_idx, reloc_type)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_PCALA_HI20 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_PCALA_LO12 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_PCALA64_HI12 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_PCALA64_LO20 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_PCREL20_S2 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s", ldr.sym_name(targ))
            }
            let mutable reloc_type: objabi::RelocType = 0
            when r.type() - objabi::ELF_RELOC_OFFSET is {
                (elf::R_LARCH_PCALA_HI20 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR_HI
                }
                (elf::R_LARCH_PCALA_LO12 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR_LO
                }
                (elf::R_LARCH_PCALA64_HI12 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR64_HI
                }
                (elf::R_LARCH_PCALA64_LO20 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR64_LO
                }
                (elf::R_LARCH_PCREL20_S2 as objabi::RelocType) => {
                    reloc_type = objabi::R_LOONG64_ADDR_PCREL20_S2
                }
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, reloc_type)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_ADD64 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_SUB64 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            if r.type() == objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_ADD64 as objabi::RelocType) {
                su.set_reloc_type(r_idx, objabi::R_LOONG64_ADD64)
            } else {
                su.set_reloc_type(r_idx, objabi::R_LOONG64_SUB64)
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_B16 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_B21 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in R_JMPxxLOONG64", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            if r.type() == objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_B16 as objabi::RelocType) {
                su.set_reloc_type(r_idx, objabi::R_JMP16_LOONG64)
            } else {
                su.set_reloc_type(r_idx, objabi::R_JMP21_LOONG64)
            }
            return true
        }
        _ => {
            if r.type() >= objabi::ELF_RELOC_OFFSET {
                ldr.errorf(s, "adddynrel: unexpected reloction type %d (%s)", r.type(), sym::reloc_name(target.arch, r.type()))
                return false
            }
        }
    }
    let mutable relocs = ldr.relocs(s)
    r = relocs.at(r_idx)
    when r.type() is {
        objabi::R_CALLLOONG64 => {
            if targ_type != sym::SDYNIMPORT {
                return true
            }
            if target.is_external() {
                return true
            }
            if r.reloc.add() != 0 {
                ldr.errorf(s, "PLT call with no-zero addend (%v)", r.reloc.add())
            }
            addpltsym(target, ldr, syms, targ)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_sym(r_idx, syms.plt)
            su.set_reloc_add(r_idx, ldr.sym_plt(targ) as int64)
            return true
        }
        objabi::R_ADDR => {
            if ldr.sym_type(s) == sym::STEXT and target.is_elf_inner() {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_LARCH_64 as uint32)
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_sym(r_idx, syms.got)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
                return true
            }
            if target.is_pie() and target.is_internal() {
                when ldr.sym_name(s) is {
                    ".dynsym" | ".rela" | ".rela.plt" | ".got.plt" | ".dynamic" => {
                        return false
                    }
                }
            } else {
                if ldr.sym_type(s) != sym::SDATA and ldr.sym_type(s) != sym::SRODATA {
                    break
                }
            }
            if target.is_elf_inner() {
                let mutable rela = ldr.make_symbol_updater(syms.rela)
                rela.add_addr_plus(target.arch, s, r.reloc.off() as int64)
                if r.reloc.siz() == 8 {
                    rela.add_uint64(target.arch, elf::r_info(0, elf::R_LARCH_RELATIVE as uint32))
                } else {
                    ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
                }
                rela.add_addr_plus(target.arch, targ, r.reloc.add())
                return true
            }
        }
        objabi::R_LOONG64_GOT_HI | objabi::R_LOONG64_GOT_LO | objabi::R_LOONG64_GOT64_HI | objabi::R_LOONG64_GOT64_LO => {
            ld::add_got_sym(target, ldr, syms, targ, elf::R_LARCH_64 as uint32)
            let mutable su = ldr.make_symbol_updater(s)
            let mutable reloc_type: objabi::RelocType = 0
            when r.type() is {
                objabi::R_LOONG64_GOT_HI => {
                    reloc_type = objabi::R_LOONG64_ADDR_HI
                }
                objabi::R_LOONG64_GOT_LO => {
                    reloc_type = objabi::R_LOONG64_ADDR_LO
                }
                objabi::R_LOONG64_GOT64_HI => {
                    reloc_type = objabi::R_LOONG64_ADDR64_HI
                }
                objabi::R_LOONG64_GOT64_LO => {
                    reloc_type = objabi::R_LOONG64_ADDR64_LO
                }
            }
            su.set_reloc_type(r_idx, reloc_type)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
    }
    return false
}

function elfsetupplt(mutable ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable gotplt: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() == 0 {
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_LOONG64_ADDR_HI, 4)
        plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x1a00000e)
        plt.add_uint32(ctxt.target.arch, 0x0011bdad)
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_LOONG64_ADDR_LO, 4)
        plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x28c001cf)
        plt.add_uint32(ctxt.target.arch, 0x02ff61ad)
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_LOONG64_ADDR_LO, 4)
        plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x2c001cc)
        plt.add_uint32(ctxt.target.arch, 0x004505ad)
        plt.add_uint32(ctxt.target.arch, 0x28c0218c)
        plt.add_uint32(ctxt.target.arch, 0x4c0001e0)
        if gotplt.size() != 0 {
            ctxt.errorf(gotplt.sym(), "got.plt is not empty at the very beginning")
        }
        gotplt.add_uint64(ctxt.target.arch, 0)
        gotplt.add_uint64(ctxt.target.arch, 0)
    }
}

function addpltsym(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    ld::adddynsym(ldr, target, syms, s)
    if target.is_elf_inner() {
        let mutable plt = ldr.make_symbol_updater(syms.plt)
        let mutable gotplt = ldr.make_symbol_updater(syms.gotplt)
        let mutable rela = ldr.make_symbol_updater(syms.rela_plt)
        if plt.size() == 0 {
            panic("plt is not set up")
        }
        plt.add_addr_plus4(target.arch, gotplt.sym(), gotplt.size())
        plt.set_uint32(target.arch, plt.size() - 4, 0x1a00000f)
        let mutable relocs = plt.relocs()
        plt.set_reloc_type(relocs.count() - 1, objabi::R_LOONG64_ADDR_HI)
        plt.add_addr_plus4(target.arch, gotplt.sym(), gotplt.size())
        plt.set_uint32(target.arch, plt.size() - 4, 0x28c001ef)
        relocs = plt.relocs()
        plt.set_reloc_type(relocs.count() - 1, objabi::R_LOONG64_ADDR_LO)
        plt.add_uint32(target.arch, 0x1c00000d)
        plt.add_uint32(target.arch, 0x4c0001e0)
        gotplt.add_addr_plus(target.arch, plt.sym(), 0)
        rela.add_addr_plus(target.arch, gotplt.sym(), gotplt.size() - 8)
        let s_dynid = ldr.sym_dynid(s)
        rela.add_uint64(target.arch, elf::r_info(s_dynid as uint32, elf::R_LARCH_JUMP_SLOT as uint32))
        rela.add_uint64(target.arch, 0)
        ldr.set_plt(s, (plt.size() - 16) as int32)
    } else {
        ldr.errorf(s, "addpltsym: unsupport binary format")
    }
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            when r.size is {
                4 => {
                    out.write64(sectoff as uint64)
                    out.write64((elf::R_LARCH_32 as uint64) | ((elfsym as uint64) << 32))
                    out.write64(r.xadd as uint64)
                }
                8 => {
                    out.write64(sectoff as uint64)
                    out.write64((elf::R_LARCH_64 as uint64) | ((elfsym as uint64) << 32))
                    out.write64(r.xadd as uint64)
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_LOONG64_TLS_LE_LO => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_TLS_LE_LO12 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_TLS_LE_HI => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_TLS_LE_HI20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_CALLLOONG64 => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_B26 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_CALL36 => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_CALL36 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_TLS_IE_HI => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_TLS_IE_PC_HI20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(0x0 as uint64)
        }
        objabi::R_LOONG64_TLS_IE_LO => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_TLS_IE_PC_LO12 as uint64) | ((elfsym as uint64) << 32))
            out.write64(0x0 as uint64)
        }
        objabi::R_LOONG64_ADDR_LO => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_PCALA_LO12 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_ADDR_HI => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_PCALA_HI20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_ADDR64_LO => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_PCALA64_LO20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_ADDR64_HI => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_PCALA64_HI12 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_ADDR_PCREL20_S2 => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_PCREL20_S2 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_LOONG64_GOT_HI => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_GOT_PC_HI20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(0x0 as uint64)
        }
        objabi::R_LOONG64_GOT_LO => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_GOT_PC_LO12 as uint64) | ((elfsym as uint64) << 32))
            out.write64(0x0 as uint64)
        }
        objabi::R_LOONG64_GOT64_HI => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_GOT64_PC_HI12 as uint64) | ((elfsym as uint64) << 32))
            out.write64(0x0 as uint64)
        }
        objabi::R_LOONG64_GOT64_LO => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_LARCH_GOT64_PC_LO20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(0x0 as uint64)
        }
        _ => {
            return false
        }
    }
    return true
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, val: int64) -> (int64, integer, boolean) {
    let mutable o: int64 = 0
    let rs = r.sym()
    if target.is_external() {
        when r.type() is {
            objabi::R_LOONG64_ADDR_HI | objabi::R_LOONG64_ADDR_LO | objabi::R_LOONG64_ADDR64_HI | objabi::R_LOONG64_ADDR64_LO | objabi::R_LOONG64_ADDR_PCREL20_S2 => {
                let (rs, _) = ld::fold_sub_symbol_offset(ldr, rs)
                let rst = ldr.sym_type(rs)
                if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and ldr.sym_sect(rs) == nil {
                    ldr.errorf(s, "missing section for %s", ldr.sym_name(rs))
                }
                return (val, 1, true)
            }
            objabi::R_LOONG64_TLS_LE_HI | objabi::R_LOONG64_TLS_LE_LO | objabi::R_CALLLOONG64 | objabi::R_LOONG64_CALL36 | objabi::R_LOONG64_TLS_IE_HI | objabi::R_LOONG64_TLS_IE_LO | objabi::R_LOONG64_GOT_HI | objabi::R_LOONG64_GOT_LO | objabi::R_LOONG64_GOT64_HI | objabi::R_LOONG64_GOT64_LO => {
                return (val, 1, true)
            }
            _ => {
                return (val, 0, false)
            }
        }
    }
    const IS_OK = true
    const NO_EXT_RELOC = 0
    when r.type() is {
        objabi::R_LOONG64_ADDR_HI | objabi::R_LOONG64_ADDR_LO | objabi::R_LOONG64_ADDR64_HI | objabi::R_LOONG64_ADDR64_LO => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let mutable t: int64 = 0
            when r.type() is {
                objabi::R_LOONG64_ADDR_LO => {
                    t = pc32_reloc_bits(r.type(), ldr.sym_addr(rs) + r.reloc.add(), pc)
                    o = (val & 0xffc003ff) | (t << 10)
                }
                objabi::R_LOONG64_ADDR_HI => {
                    t = pc32_reloc_bits(r.type(), ldr.sym_addr(rs) + r.reloc.add(), pc)
                    o = (val & 0xfe00001f) | (t << 5)
                }
                objabi::R_LOONG64_ADDR64_LO => {
                    t = pc64_reloc_bits(r.type(), ldr.sym_addr(rs) + r.reloc.add(), pc - 8)
                    o = (val & 0xfe00001f) | (t << 5)
                }
                objabi::R_LOONG64_ADDR64_HI => {
                    t = pc64_reloc_bits(r.type(), ldr.sym_addr(rs) + r.reloc.add(), pc - 12)
                    o = (val & 0xffc003ff) | (t << 10)
                }
            }
            return (o, NO_EXT_RELOC, IS_OK)
        }
        objabi::R_LOONG64_ADDR_PCREL20_S2 => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let t = (ldr.sym_addr(rs) + r.reloc.add() - pc) >> 2
            if t < -1 << 21 or t >= 1 << 21 {
                ldr.errorf(s, "reloc: R_LOONG64_ADDR_PCREL20_S2, offset out of range %d", t)
            }
            return ((val & 0xfe00001f) | ((t & 0xfffff) << 5), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_LOONG64_TLS_LE_HI | objabi::R_LOONG64_TLS_LE_LO => {
            let t = ldr.sym_addr(rs) + r.reloc.add()
            if t < -1 << 31 or t >= 1 << 31 {
                ldr.errorf(s, "reloc: R_LOONG64_TLS_LE_HI/LO, TLS offset out of range %d", t)
            }
            if r.type() == objabi::R_LOONG64_TLS_LE_LO {
                return ((val & 0xffc003ff) | ((t & 0xfff) << 10), NO_EXT_RELOC, IS_OK)
            }
            return ((val & 0xfe00001f) | (((t >> 12) << 5) & 0x1ffffe0), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_CALLLOONG64 => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let t = ldr.sym_addr(rs) + r.reloc.add() - pc
            if t < -1 << 27 or t >= 1 << 27 {
                ldr.errorf(s, "reloc: R_CALLLOONG64, program too large, call relocation distance = %d", t)
            }
            return ((val & 0xfc000000) | (((t >> 2) & 0xffff) << 10) | (((t >> 2) & 0x3ff0000) >> 16), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_LOONG64_CALL36 => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let t = (ldr.sym_addr(rs) + r.reloc.add() - pc) >> 2
            if t < -1 << 37 or t >= 1 << 37 {
                ldr.errorf(s, "reloc: R_LOONG64_CALL36, program too large, call relocation distance = %d", t)
            }
            let pcaddu18i = (val & 0xfe00001f) | (((t + 0x8000) >> 16) << 5)
            let jirl = ((val >> 32) & 0xfc0003ff) | ((t & 0xffff) << 10)
            return (pcaddu18i | (jirl << 32), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_JMP16_LOONG64 | objabi::R_JMP21_LOONG64 => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let t = ldr.sym_addr(rs) + r.reloc.add() - pc
            if r.type() == objabi::R_JMP16_LOONG64 {
                if t < -1 << 17 or t >= 1 << 17 {
                    ldr.errorf(s, "reloc: R_JMP16LOONG64, program too large, jmp relocation distance = %d", t)
                }
                return ((val & 0xfc0003ff) | (((t >> 2) & 0xffff) << 10), NO_EXT_RELOC, IS_OK)
            }
            if t < -1 << 22 or t >= 1 << 22 {
                ldr.errorf(s, "reloc: R_JMP21LOONG64, program too large, call relocation distance = %d", t)
            }
            return ((val & 0xfc0003e0) | (((t >> 2) & 0xffff) << 10) | (((t >> 2) & 0x1f0000) >> 16), NO_EXT_RELOC, IS_OK)
        }
        objabi::R_LOONG64_TLS_IE_HI | objabi::R_LOONG64_TLS_IE_LO => {
            if target.is_pie() and target.is_elf_inner() {
                if not target.is_linux() {
                    ldr.errorf(s, "TLS reloc on unsupported OS %v", target.head_type)
                }
                let t = ldr.sym_addr(rs) + r.reloc.add()
                if t < -1 << 31 or t >= 1 << 31 {
                    ldr.errorf(s, "reloc: R_LOONG64_TLS_IE_HI/LO, TLS offset out of range %d", t)
                }
                if r.type() == objabi::R_LOONG64_TLS_IE_HI {
                    return (0x14000000 | (val & 0x1f) | ((t >> 12) << 5), NO_EXT_RELOC, IS_OK)
                }
                return (0x03800000 | (val & 0x3ff) | ((t & 0xfff) << 10), NO_EXT_RELOC, IS_OK)
            } else {
                log::fatalf("cannot handle R_LOONG64_TLS_IE_x (sym %s) when linking internally", ldr.sym_name(rs))
            }
        }
        objabi::R_LOONG64_ADD64 | objabi::R_LOONG64_SUB64 => {
            if r.type() == objabi::R_LOONG64_ADD64 {
                return (val + ldr.sym_addr(rs) + r.reloc.add(), NO_EXT_RELOC, IS_OK)
            }
            return (val - (ldr.sym_addr(rs) + r.reloc.add()), NO_EXT_RELOC, IS_OK)
        }
    }
    return (val, 0, false)
}

function archrelocvariant(_: &ld::Target, _: &loader::Loader, _: loader::Reloc, _: sym::RelocVariant, _: loader::Sym, _: int64, _: [byte]) -> int64 {
    return -1
}

function extreloc(target: &ld::Target, ldr: &loader::Loader, r: loader::Reloc, s: loader::Sym) -> (loader::ExtReloc, boolean) {
    when r.type() is {
        objabi::R_LOONG64_ADDR_HI | objabi::R_LOONG64_ADDR_LO | objabi::R_LOONG64_ADDR64_HI | objabi::R_LOONG64_ADDR64_LO | objabi::R_LOONG64_GOT_HI | objabi::R_LOONG64_GOT_LO | objabi::R_LOONG64_GOT64_HI | objabi::R_LOONG64_GOT64_LO => {
            return (ld::extreloc_via_outer_sym(ldr, r, s), true)
        }
        objabi::R_LOONG64_TLS_LE_HI | objabi::R_LOONG64_TLS_LE_LO | objabi::R_CALLLOONG64 | objabi::R_LOONG64_TLS_IE_HI | objabi::R_LOONG64_TLS_IE_LO => {
            return (ld::extreloc_simple(ldr, r), true)
        }
    }
    return (loader::ExtReloc {}, false)
}

// Comments from copying binutils/bfd/elfnn-loongarch.c
// For example: pc is 0x11000010000100, symbol is 0x1812348ffff812
// offset = (0x1812348ffff812 & ~0xfff) - (0x11000010000100 & ~0xfff)
// offset = 0x712347ffff000
// lo12: 0x1812348ffff812 & 0xfff = 0x812
// hi20: 0x7ffff + 0x1(lo12 > 0x7ff) = 0x80000
// lo20: 0x71234 - 0x1(lo12 > 0x7ff) + 0x1(hi20 > 0x7ffff)
// hi12: 0x0
// pcalau12i $t1, hi20 (0x80000)
// $t1 = 0x11000010000100 + sign-extend(0x80000 << 12)
// = 0x11000010000100 + 0xffffffff80000000
// = 0x10ffff90000000
// addi.d $t0, $zero, lo12 (0x812)
// $t0 = 0xfffffffffffff812 (if lo12 > 0x7ff, because sign-extend,
// lo20 need to sub 0x1)
// lu32i.d $t0, lo20 (0x71234)
// $t0 = {0x71234, 0xfffff812}
// = 0x71234fffff812
// lu52i.d $t0, hi12 (0x0)
// $t0 = {0x0, 0x71234fffff812}
// = 0x71234fffff812
function pc32_reloc_bits(reloc: objabi::RelocType, tgt: int64, pc: int64) -> int64 {
    let lo12 = tgt & 0xfff
    if reloc == objabi::R_LOONG64_ADDR_LO {
        return lo12
    }
    let mutable off = (tgt & ~0xfff) - (pc & ~0xfff)
    if lo12 >= 0x800 {
        off += 0x1000
    }
    return (off >> 12) & 0xfffff
}

function pc64_reloc_bits(reloc: objabi::RelocType, tgt: int64, pc: int64) -> int64 {
    let lo12 = tgt & 0xfff
    let mutable off = (tgt & ~0xfff) - (pc & ~0xfff)
    if lo12 >= 0x800 {
        off += 0x1000 - 0x100000000
    }
    if off & 0x80000000 != 0 {
        off += 0x100000000
    }
    if reloc == objabi::R_LOONG64_ADDR64_LO {
        return (off >> 32) & 0xfffff
    }
    return (off >> 52) & 0xfff
}

// Convert the direct jump relocation r to refer to a trampoline if the target is too far.
function trampoline(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, ri: integer, rs: loader::Sym, s: loader::Sym) {
    let mutable relocs = ldr.relocs(s)
    let mutable r = relocs.at(ri)
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_B26 as objabi::RelocType) | objabi::R_CALLLOONG64 => {
            let mutable t: int64 = 0
            if ldr.sym_value(rs) != 0 {
                t = ldr.sym_value(rs) + r.reloc.add() - (ldr.sym_value(s) + (r.reloc.off() as int64))
            }
            if t >= 1 << 27 or t < -1 << 27 or ldr.sym_value(rs) == 0 or (*ld::flag_debug_tramp > 1 and (ldr.sym_pkg(s) == "" or ldr.sym_pkg(s) != ldr.sym_pkg(rs))) {
                let mutable tramp: loader::Sym = 0
                {
                    let mutable i = 0
                    loop {
                        let o_name = ldr.sym_name(rs)
                        let name = o_name + fmt::sprintf("%+x-tramp%d", r.reloc.add(), i)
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
                        t = ldr.sym_value(tramp) - (ldr.sym_value(s) + (r.reloc.off() as int64))
                        if t >= -1 << 27 and t < 1 << 27 {
                            break
                        }
                        i += 1
                    }
                }
                if ldr.sym_type(tramp) == 0 {
                    let trampb = ldr.make_symbol_updater(tramp)
                    ctxt.add_tramp(trampb, ldr.sym_type(s))
                    if ldr.sym_type(rs) == sym::SDYNIMPORT {
                        if r.reloc.add() != 0 {
                            ctxt.errorf(s, "nonzero addend for DYNIMPORT call: %v+%d", ldr.sym_name(rs), r.reloc.add())
                        }
                        gentrampgot(ctxt, ldr, trampb, rs)
                    } else {
                        gentramp(ctxt, ldr, trampb, rs, r.reloc.add())
                    }
                }
                let mutable sb = ldr.make_symbol_updater(s)
                let mutable relocs = sb.relocs()
                let mutable r = relocs.at(ri)
                r.set_sym(tramp)
                r.reloc.set_add(0)
            }
        }
        _ => {
            ctxt.errorf(s, "trampoline called with non-jump reloc: %d (%s)", r.type(), sym::reloc_name(ctxt.target.arch, r.type()))
        }
    }
}

// generate a trampoline to target+offset.
function gentramp(ctxt: &ld::Link, ldr: &loader::Loader, mutable tramp: &loader::SymbolBuilder, target: loader::Sym, offset: int64) {
    tramp.set_size(12)
    let p = ([byte])::with_length(tramp.size())
    let o1 = 0x1a000014 as uint32
    ctxt.target.arch.byte_order.put_uint32(p, o1)
    let (mutable r1, _) = tramp.add_rel(objabi::R_LOONG64_ADDR_HI)
    r1.reloc.set_off(0)
    r1.reloc.set_siz(4)
    r1.set_sym(target)
    r1.reloc.set_add(offset)
    let o2 = 0x02c00294 as uint32
    ctxt.target.arch.byte_order.put_uint32(p[4..], o2)
    let (mutable r2, _) = tramp.add_rel(objabi::R_LOONG64_ADDR_LO)
    r2.reloc.set_off(4)
    r2.reloc.set_siz(4)
    r2.set_sym(target)
    r2.reloc.set_add(offset)
    let o3 = 0x4c000280 as uint32
    ctxt.target.arch.byte_order.put_uint32(p[8..], o3)
    tramp.set_data(p)
}

function gentrampgot(ctxt: &ld::Link, ldr: &loader::Loader, mutable tramp: &loader::SymbolBuilder, target: loader::Sym) {
    tramp.set_size(12)
    let p = ([byte])::with_length(tramp.size())
    let o1 = 0x1a000014 as uint32
    ctxt.target.arch.byte_order.put_uint32(p, o1)
    let (mutable r1, _) = tramp.add_rel(objabi::R_LOONG64_GOT_HI)
    r1.reloc.set_off(0)
    r1.reloc.set_siz(4)
    r1.set_sym(target)
    let o2 = 0x28c00294 as uint32
    ctxt.target.arch.byte_order.put_uint32(p[4..], o2)
    let (mutable r2, _) = tramp.add_rel(objabi::R_LOONG64_GOT_LO)
    r2.reloc.set_off(4)
    r2.reloc.set_siz(4)
    r2.set_sym(target)
    let o3 = 0x4c000280 as uint32
    ctxt.target.arch.byte_order.put_uint32(p[8..], o3)
    tramp.set_data(p)
}

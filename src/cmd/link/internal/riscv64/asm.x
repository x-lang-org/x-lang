// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/riscv64/asm.go
module riscv64

import cmd.internal.obj.riscv
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import fmt
import log
import sort

// FAKE_LABEL_NAME matches the RISCV_FAKE_LABEL_NAME from binutils.
const FAKE_LABEL_NAME = ".L0 "

function gentext(ctxt: &ld::Link, ldr: &loader::Loader) {
    let (mutable initfunc, addmoduledata) = ld::prepare_addmoduledata(ctxt)
    if initfunc == nil {
        return
    }
    let mutable sz = initfunc.add_sym_ref(ctxt.target.arch, ctxt.moduledata, 0, objabi::R_RISCV_PCREL_ITYPE, 8)
    initfunc.set_uint32(ctxt.target.arch, sz - 8, 0x00000517)
    initfunc.set_uint32(ctxt.target.arch, sz - 4, 0x00050513)
    sz = initfunc.add_sym_ref(ctxt.target.arch, addmoduledata, 0, objabi::R_RISCV_JAL, 4)
    initfunc.set_uint32(ctxt.target.arch, sz - 4, 0x0000006f)
}

function find_hi20_reloc(mutable ldr: &loader::Loader, s: loader::Sym, val: int64) -> &loader::Reloc {
    let outer = ldr.outer_sym(s)
    if outer == 0 {
        return nil
    }
    let mutable relocs = ldr.relocs(outer)
    let start = sort::search(relocs.count(), function(i: integer) -> boolean {
        return ldr.sym_value(outer) + (relocs.at(i).reloc.off() as int64) >= val
    })
    {
        let mutable idx = start
        while idx < relocs.count() {
            let mutable r = relocs.at(idx)
            if ldr.sym_value(outer) + (r.reloc.off() as int64) != val {
                break
            }
            if r.type() == objabi::R_RISCV_GOT_HI20 or r.type() == objabi::R_RISCV_PCREL_HI20 {
                return &r
            }
            idx += 1
        }
    }
    return nil
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_CALL as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_CALL_PLT as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in RISCV call", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_CALL)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_GOT_HI20 as objabi::RelocType) => {
            if targ_type != sym::SDYNIMPORT {
            }
            ld::add_got_sym(target, ldr, syms, targ, elf::R_RISCV_64 as uint32)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_GOT_HI20)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_PCREL_HI20 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_PCREL_HI20)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_PCREL_LO12_I as objabi::RelocType) => {
            if r.reloc.add() != 0 {
                ldr.errorf(s, "R_RISCV_PCREL_LO12_I with non-zero addend")
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_PCREL_LO12_I)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_PCREL_LO12_S as objabi::RelocType) => {
            if r.reloc.add() != 0 {
                ldr.errorf(s, "R_RISCV_PCREL_LO12_S with non-zero addend")
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_PCREL_LO12_S)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_32_PCREL as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_64 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_ADD32 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_ADD32)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_SUB32 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_SUB32)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_RVC_BRANCH as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_RVC_BRANCH)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_RVC_JUMP as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_RVC_JUMP)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_BRANCH as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_BRANCH)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_RELAX as objabi::RelocType) => {
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_RISCV_JAL as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_RISCV_JAL)
            return true
        }
        _ => {
            if r.type() >= objabi::ELF_RELOC_OFFSET {
                ldr.errorf(s, "unexpected relocation type %d (%s)", r.type(), sym::reloc_name(target.arch, r.type()))
                return false
            }
        }
    }
    let mutable relocs = ldr.relocs(s)
    r = relocs.at(r_idx)
    when r.type() is {
        objabi::R_RISCV_CALL => {
            if targ_type != sym::SDYNIMPORT {
                return true
            }
            if target.is_external() {
                return true
            }
            if r.reloc.add() != 0 {
                ldr.errorf(s, "PLT reference with non-zero addend (%v)", r.reloc.add())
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

function gen_syms_late(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    if ctxt.target.link_mode != ld::LINK_EXTERNAL {
        return
    }
    if ctxt.textp == nil {
        log::fatal("genSymsLate called before Textp has been assigned")
    }
    let mutable hi20_syms: [loader::Sym] = nil
    for s in ctxt.textp {
        let mutable relocs = ldr.relocs(s)
        {
            let mutable ri = 0
            while ri < relocs.count() {
                let mutable r = relocs.at(ri)
                if r.type() != objabi::R_RISCV_CALL and r.type() != objabi::R_RISCV_PCREL_ITYPE and r.type() != objabi::R_RISCV_PCREL_STYPE and r.type() != objabi::R_RISCV_TLS_IE and r.type() != objabi::R_RISCV_GOT_PCREL_ITYPE {
                    ri += 1
                    continue
                }
                if r.reloc.off() == 0 and ldr.sym_type(s).is_text() {
                    ri += 1
                    continue
                }
                let mutable sb = ldr.make_symbol_builder(FAKE_LABEL_NAME)
                sb.set_type(sym::STEXT)
                sb.set_value(ldr.sym_value(s) + (r.reloc.off() as int64))
                sb.set_local(true)
                sb.set_reachable(true)
                sb.set_visibility_hidden(true)
                sb.set_sect(ldr.sym_sect(s))
                {
                    let outer = ldr.outer_sym(s)
                    if outer != 0 {
                        ldr.add_interior_sym(outer, sb.sym())
                    }
                }
                hi20_syms = hi20_syms.appending(sb.sym())
                ri += 1
            }
        }
    }
    ctxt.textp = ctxt.textp.extend(hi20_syms)
    ldr.sort_syms(ctxt.textp)
}

function find_hi20_symbol(ctxt: &ld::Link, mutable ldr: &loader::Loader, val: int64) -> loader::Sym {
    let idx = sort::search(ctxt.textp.length(), function(i: integer) -> boolean {
        return ldr.sym_value(ctxt.textp[i]) >= val
    })
    if idx >= ctxt.textp.length() {
        return 0
    }
    {
        let s = ctxt.textp[idx]
        if ldr.sym_value(s) == val and ldr.sym_type(s).is_text() {
            return s
        }
    }
    return 0
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            out.write64(sectoff as uint64)
            when r.size is {
                4 => {
                    out.write64((elf::R_RISCV_32 as uint64) | ((elfsym as uint64) << 32))
                }
                8 => {
                    out.write64((elf::R_RISCV_64 as uint64) | ((elfsym as uint64) << 32))
                }
                _ => {
                    ld::errorf("unknown size %d for %v relocation", r.size, r.type)
                    return false
                }
            }
            out.write64(r.xadd as uint64)
        }
        objabi::R_RISCV_JAL | objabi::R_RISCV_JAL_TRAMP => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_RISCV_JAL as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        objabi::R_RISCV_CALL | objabi::R_RISCV_PCREL_ITYPE | objabi::R_RISCV_PCREL_STYPE | objabi::R_RISCV_TLS_IE | objabi::R_RISCV_GOT_PCREL_ITYPE => {
            let mutable relocs = ldr.relocs(s)
            let offset = relocs.at(ri).reloc.off() as int64
            let hi20_sym = find_hi20_symbol(ctxt, ldr, ldr.sym_value(s) + offset)
            if hi20_sym == 0 {
                ld::errorf("failed to find text symbol for HI20 relocation at %d (%x)", sectoff, ldr.sym_value(s) + offset)
                return false
            }
            let hi20_elf_sym = ld::elf_sym_for_reloc(ctxt, hi20_sym)
            let mutable hi_rel: elf::R_RISCV = 0
            let mutable lo_rel: elf::R_RISCV = 0
            when r.type is {
                objabi::R_RISCV_CALL | objabi::R_RISCV_PCREL_ITYPE => {
                    (hi_rel, lo_rel) = (elf::R_RISCV_PCREL_HI20, elf::R_RISCV_PCREL_LO12_I)
                }
                objabi::R_RISCV_PCREL_STYPE => {
                    (hi_rel, lo_rel) = (elf::R_RISCV_PCREL_HI20, elf::R_RISCV_PCREL_LO12_S)
                }
                objabi::R_RISCV_TLS_IE => {
                    (hi_rel, lo_rel) = (elf::R_RISCV_TLS_GOT_HI20, elf::R_RISCV_PCREL_LO12_I)
                }
                objabi::R_RISCV_GOT_PCREL_ITYPE => {
                    (hi_rel, lo_rel) = (elf::R_RISCV_GOT_HI20, elf::R_RISCV_PCREL_LO12_I)
                }
            }
            out.write64(sectoff as uint64)
            out.write64((hi_rel as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
            out.write64((sectoff + 4) as uint64)
            out.write64((lo_rel as uint64) | ((hi20_elf_sym as uint64) << 32))
            out.write64(0 as uint64)
        }
        objabi::R_RISCV_TLS_LE => {
            out.write64(sectoff as uint64)
            out.write64((elf::R_RISCV_TPREL_HI20 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
            out.write64((sectoff + 4) as uint64)
            out.write64((elf::R_RISCV_TPREL_LO12_I as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
        }
        _ => {
            return false
        }
    }
    return true
}

function elfsetupplt(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable gotplt: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() != 0 {
        return
    }
    if gotplt.size() != 0 {
        ctxt.errorf(gotplt.sym(), "got.plt is not empty")
    }
    plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 0, objabi::R_RISCV_PCREL_HI20, 4)
    plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x00000397)
    let mutable sb = ldr.make_symbol_builder(FAKE_LABEL_NAME)
    sb.set_type(sym::STEXT)
    sb.set_value(ldr.sym_value(plt.sym()) + plt.size() - 4)
    sb.set_local(true)
    sb.set_reachable(true)
    sb.set_visibility_hidden(true)
    plt.add_interior_sym(sb.sym())
    plt.add_uint32(ctxt.target.arch, 0x41c30333)
    plt.add_sym_ref(ctxt.target.arch, sb.sym(), 0, objabi::R_RISCV_PCREL_LO12_I, 4)
    plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x0003be03)
    plt.add_uint32(ctxt.target.arch, 0xfd430313)
    plt.add_sym_ref(ctxt.target.arch, sb.sym(), 0, objabi::R_RISCV_PCREL_LO12_I, 4)
    plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x00038293)
    plt.add_uint32(ctxt.target.arch, 0x00135313)
    plt.add_uint32(ctxt.target.arch, 0x0082b283)
    plt.add_uint32(ctxt.target.arch, 0x00008e02)
    gotplt.add_addr_plus(ctxt.target.arch, dynamic, 0)
    gotplt.add_uint64(ctxt.target.arch, 0)
}

function addpltsym(target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    ld::adddynsym(ldr, target, syms, s)
    let mutable plt = ldr.make_symbol_updater(syms.plt)
    let mutable gotplt = ldr.make_symbol_updater(syms.gotplt)
    let mutable rela = ldr.make_symbol_updater(syms.rela_plt)
    if plt.size() == 0 {
        panic("plt is not set up")
    }
    plt.add_sym_ref(target.arch, gotplt.sym(), gotplt.size(), objabi::R_RISCV_PCREL_HI20, 4)
    plt.set_uint32(target.arch, plt.size() - 4, 0x00000e17)
    let mutable sb = ldr.make_symbol_builder(FAKE_LABEL_NAME)
    sb.set_type(sym::STEXT)
    sb.set_value(ldr.sym_value(plt.sym()) + plt.size() - 4)
    sb.set_local(true)
    sb.set_reachable(true)
    sb.set_visibility_hidden(true)
    plt.add_interior_sym(sb.sym())
    plt.add_sym_ref(target.arch, sb.sym(), 0, objabi::R_RISCV_PCREL_LO12_I, 4)
    plt.set_uint32(target.arch, plt.size() - 4, 0x000e3e03)
    plt.add_uint32(target.arch, 0x000e0367)
    plt.add_uint32(target.arch, 0x00000001)
    ldr.set_plt(s, (plt.size() - 16) as int32)
    gotplt.add_addr_plus(target.arch, plt.sym(), 0)
    rela.add_addr_plus(target.arch, gotplt.sym(), gotplt.size() - 8)
    let s_dynid = ldr.sym_dynid(s)
    rela.add_uint64(target.arch, elf::r_info(s_dynid as uint32, elf::R_RISCV_JUMP_SLOT as uint32))
    rela.add_uint64(target.arch, 0)
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    log::fatalf("machoreloc1 not implemented")
    return false
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, mutable val: int64) -> (int64, integer, boolean) {
    let mutable rs = r.sym()
    let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
    if r.type() == objabi::R_RISCV_JAL_TRAMP {
        let mutable relocs = ldr.relocs(rs)
        if relocs.count() != 1 {
            ldr.errorf(s, "trampoline %v has %d relocations", ldr.sym_name(rs), relocs.count())
        }
        let mutable tr = relocs.at(0)
        if tr.type() != objabi::R_RISCV_CALL {
            ldr.errorf(s, "trampoline %v has unexpected relocation %v", ldr.sym_name(rs), tr.type())
        }
        let trs = tr.sym()
        if ldr.sym_value(trs) != 0 and ldr.sym_type(trs) != sym::SDYNIMPORT and ldr.sym_type(trs) != sym::SUNDEFEXT {
            let trs_off = ldr.sym_value(trs) + tr.reloc.add() - pc
            if trs_off >= -(1 << 20) and trs_off < 1 << 20 {
                r.set_type(objabi::R_RISCV_JAL)
                r.set_sym(trs)
                r.reloc.set_add(tr.reloc.add())
                rs = trs
            }
        }
    }
    if target.is_external() {
        when r.type() is {
            objabi::R_RISCV_JAL | objabi::R_RISCV_JAL_TRAMP => {
                return (val, 1, true)
            }
            objabi::R_RISCV_CALL | objabi::R_RISCV_PCREL_ITYPE | objabi::R_RISCV_PCREL_STYPE | objabi::R_RISCV_TLS_IE | objabi::R_RISCV_TLS_LE | objabi::R_RISCV_GOT_PCREL_ITYPE => {
                return (val, 2, true)
            }
        }
        return (val, 0, false)
    }
    let off = ldr.sym_value(rs) + r.reloc.add() - pc
    when r.type() is {
        objabi::R_RISCV_JAL | objabi::R_RISCV_JAL_TRAMP => {
            let (imm, err) = riscv::encode_j_immediate(off)
            if err != nil {
                ldr.errorf(s, "cannot encode J-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
            }
            let imm_mask = riscv::J_TYPE_IMM_MASK as int64
            val = (val & ~imm_mask) | imm
            return (val, 0, true)
        }
        objabi::R_RISCV_TLS_IE => {
            log::fatalf("cannot handle R_RISCV_TLS_IE (sym %s) when linking internally", ldr.sym_name(s))
            return (val, 0, false)
        }
        objabi::R_RISCV_TLS_LE => {
            let off = r.reloc.add()
            let (low, high, mutable err) = riscv::split32_bit_immediate(off)
            if err != nil {
                ldr.errorf(s, "relocation does not fit in 32-bits: %d", off)
            }
            let mutable lui_imm: int64 = 0
            (lui_imm, err) = riscv::encode_u_immediate(high)
            if err != nil {
                ldr.errorf(s, "cannot encode R_RISCV_TLS_LE LUI relocation offset for %s: %v", ldr.sym_name(rs), err)
            }
            let mutable addiw_imm: int64 = 0
            (addiw_imm, err) = riscv::encode_i_immediate(low)
            if err != nil {
                ldr.errorf(s, "cannot encode R_RISCV_TLS_LE I-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
            }
            let mutable lui = val as uint32 as int64
            let mutable addiw = (val >> 32) as uint32 as int64
            lui = (lui & ~riscv::U_TYPE_IMM_MASK) | (lui_imm as uint32 as int64)
            addiw = (addiw & ~riscv::I_TYPE_IMM_MASK) | (addiw_imm as uint32 as int64)
            return ((addiw << 32) | lui, 0, true)
        }
        objabi::R_RISCV_BRANCH => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let off = ldr.sym_value(rs) + r.reloc.add() - pc
            let (imm, err) = riscv::encode_b_immediate(off)
            if err != nil {
                ldr.errorf(s, "cannot encode B-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
            }
            let ins = ((val as uint32 as int64) & ~riscv::B_TYPE_IMM_MASK) | (imm as uint32 as int64)
            return (ins, 0, true)
        }
        objabi::R_RISCV_RVC_BRANCH | objabi::R_RISCV_RVC_JUMP => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let off = ldr.sym_value(rs) + r.reloc.add() - pc
            let mutable err: Error = nil
            let mutable imm: int64 = 0
            let mutable imm_mask: int64 = 0
            when r.type() is {
                objabi::R_RISCV_RVC_BRANCH => {
                    imm_mask = riscv::CB_TYPE_IMM_MASK
                    (imm, err) = riscv::encode_cb_immediate(off)
                    if err != nil {
                        ldr.errorf(s, "cannot encode CB-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
                    }
                }
                objabi::R_RISCV_RVC_JUMP => {
                    imm_mask = riscv::CJ_TYPE_IMM_MASK
                    (imm, err) = riscv::encode_cj_immediate(off)
                    if err != nil {
                        ldr.errorf(s, "cannot encode CJ-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
                    }
                }
                _ => {
                    panic(fmt::sprintf("unknown relocation type: %v", r.type()))
                }
            }
            let ins = ((val as uint16 as int64) & ~imm_mask) | (imm as uint16 as int64)
            return (ins, 0, true)
        }
        objabi::R_RISCV_GOT_HI20 | objabi::R_RISCV_PCREL_HI20 => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let off = ldr.sym_value(rs) + r.reloc.add() - pc
            let (_, high, mutable err) = riscv::split32_bit_immediate(off)
            if err != nil {
                ldr.errorf(s, "relocation does not fit in 32-bits: %d", off)
            }
            let mutable auipc_imm: int64 = 0
            (auipc_imm, err) = riscv::encode_u_immediate(high)
            if err != nil {
                ldr.errorf(s, "cannot encode R_RISCV_PCREL_ AUIPC relocation offset for %s: %v", ldr.sym_name(rs), err)
            }
            let mutable auipc = val as uint32 as int64
            auipc = (auipc & ~riscv::U_TYPE_IMM_MASK) | (auipc_imm as uint32 as int64)
            return (auipc, 0, true)
        }
        objabi::R_RISCV_PCREL_LO12_I | objabi::R_RISCV_PCREL_LO12_S => {
            let mutable hi20_reloc = find_hi20_reloc(ldr, rs, ldr.sym_value(rs))
            if hi20_reloc == nil {
                ldr.errorf(s, "missing HI20 relocation for LO12 relocation with %s (%d)", ldr.sym_name(rs), rs)
            }
            let pc = ldr.sym_value(s) + (hi20_reloc.reloc.off() as int64)
            let off = ldr.sym_value(hi20_reloc.sym()) + hi20_reloc.reloc.add() - pc
            let (low, _, mutable err) = riscv::split32_bit_immediate(off)
            if err != nil {
                ldr.errorf(s, "relocation does not fit in 32-bits: %d", off)
            }
            let mutable imm: int64 = 0
            let mutable imm_mask: int64 = 0
            when r.type() is {
                objabi::R_RISCV_PCREL_LO12_I => {
                    imm_mask = riscv::I_TYPE_IMM_MASK
                    (imm, err) = riscv::encode_i_immediate(low)
                    if err != nil {
                        ldr.errorf(s, "cannot encode objabi.R_RISCV_PCREL_LO12_I I-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
                    }
                }
                objabi::R_RISCV_PCREL_LO12_S => {
                    imm_mask = riscv::S_TYPE_IMM_MASK
                    (imm, err) = riscv::encode_s_immediate(low)
                    if err != nil {
                        ldr.errorf(s, "cannot encode R_RISCV_PCREL_LO12_S S-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
                    }
                }
                _ => {
                    panic(fmt::sprintf("unknown relocation type: %v", r.type()))
                }
            }
            let mutable ins = val as uint32 as int64
            ins = (ins & ~imm_mask) | (imm as uint32 as int64)
            return (ins, 0, true)
        }
        objabi::R_RISCV_CALL | objabi::R_RISCV_PCREL_ITYPE | objabi::R_RISCV_PCREL_STYPE => {
            let (low, high, mutable err) = riscv::split32_bit_immediate(off)
            if err != nil {
                ldr.errorf(s, "pc-relative relocation does not fit in 32 bits: %d", off)
            }
            let mutable auipc_imm: int64 = 0
            (auipc_imm, err) = riscv::encode_u_immediate(high)
            if err != nil {
                ldr.errorf(s, "cannot encode AUIPC relocation offset for %s: %v", ldr.sym_name(rs), err)
            }
            let mutable second_imm: int64 = 0
            let mutable second_imm_mask: int64 = 0
            when r.type() is {
                objabi::R_RISCV_CALL | objabi::R_RISCV_PCREL_ITYPE => {
                    second_imm_mask = riscv::I_TYPE_IMM_MASK
                    (second_imm, err) = riscv::encode_i_immediate(low)
                    if err != nil {
                        ldr.errorf(s, "cannot encode I-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
                    }
                }
                objabi::R_RISCV_PCREL_STYPE => {
                    second_imm_mask = riscv::S_TYPE_IMM_MASK
                    (second_imm, err) = riscv::encode_s_immediate(low)
                    if err != nil {
                        ldr.errorf(s, "cannot encode S-type instruction relocation offset for %s: %v", ldr.sym_name(rs), err)
                    }
                }
                _ => {
                    panic(fmt::sprintf("unknown relocation type: %v", r.type()))
                }
            }
            let mutable auipc = val as uint32 as int64
            let mutable second = (val >> 32) as uint32 as int64
            auipc = (auipc & ~riscv::U_TYPE_IMM_MASK) | (auipc_imm as uint32 as int64)
            second = (second & ~second_imm_mask) | (second_imm as uint32 as int64)
            return ((second << 32) | auipc, 0, true)
        }
        objabi::R_RISCV_ADD32 => {
            let addr = val + ldr.sym_value(rs) + r.reloc.add()
            return (addr as uint32 as int64, 0, true)
        }
        objabi::R_RISCV_SUB32 => {
            let addr = val - ldr.sym_value(rs) - r.reloc.add()
            return (addr as uint32 as int64, 0, true)
        }
    }
    return (val, 0, false)
}

function archrelocvariant(_: &ld::Target, _: &loader::Loader, _: loader::Reloc, _: sym::RelocVariant, _: loader::Sym, _: int64, _: [byte]) -> int64 {
    log::fatalf("archrelocvariant")
    return -1
}

function extreloc(target: &ld::Target, ldr: &loader::Loader, r: loader::Reloc, s: loader::Sym) -> (loader::ExtReloc, boolean) {
    when r.type() is {
        objabi::R_RISCV_JAL | objabi::R_RISCV_JAL_TRAMP => {
            return (ld::extreloc_simple(ldr, r), true)
        }
        objabi::R_RISCV_CALL | objabi::R_RISCV_PCREL_ITYPE | objabi::R_RISCV_PCREL_STYPE | objabi::R_RISCV_TLS_IE | objabi::R_RISCV_TLS_LE | objabi::R_RISCV_GOT_PCREL_ITYPE => {
            return (ld::extreloc_via_outer_sym(ldr, r, s), true)
        }
    }
    return (loader::ExtReloc {}, false)
}

function trampoline(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, ri: integer, rs: loader::Sym, s: loader::Sym) {
    let mutable relocs = ldr.relocs(s)
    let mutable r = relocs.at(ri)
    when r.type() is {
        objabi::R_RISCV_JAL => {
            let pc = ldr.sym_value(s) + (r.reloc.off() as int64)
            let off = ldr.sym_value(rs) + r.reloc.add() - pc
            if ldr.sym_value(rs) != 0 and off >= -(1 << 20) and off < 1 << 20 and (*ld::flag_debug_tramp <= 1 or ldr.sym_pkg(s) == ldr.sym_pkg(rs)) {
                break
            }
            let mutable tramp: loader::Sym = 0
            {
                let mutable i = 0
                loop {
                    let o_name = ldr.sym_name(rs)
                    let mutable name = fmt::sprintf("%s-tramp%d", o_name, i)
                    if r.reloc.add() != 0 {
                        name = fmt::sprintf("%s%+x-tramp%d", o_name, r.reloc.add(), i)
                    }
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
                    let tramp_off = ldr.sym_value(tramp) - (ldr.sym_value(s) + (r.reloc.off() as int64))
                    if tramp_off >= -(1 << 20) and tramp_off < 1 << 20 {
                        break
                    }
                    i += 1
                }
            }
            if ldr.sym_type(tramp) == 0 {
                let trampb = ldr.make_symbol_updater(tramp)
                ctxt.add_tramp(trampb, ldr.sym_type(s))
                gen_call_tramp(ctxt.target.arch, ctxt.target.link_mode, ldr, trampb, rs, r.reloc.add())
            }
            let mutable sb = ldr.make_symbol_updater(s)
            if ldr.sym_value(rs) == 0 {
                sb.set_reloc_type(ri, objabi::R_RISCV_JAL_TRAMP)
            }
            let mutable relocs = sb.relocs()
            let mutable r = relocs.at(ri)
            r.set_sym(tramp)
            r.reloc.set_add(0)
        }
        objabi::R_RISCV_CALL => {
        }
        _ => {
            ctxt.errorf(s, "trampoline called with non-jump reloc: %d (%s)", r.type(), sym::reloc_name(ctxt.target.arch, r.type()))
        }
    }
}

function gen_call_tramp(arch: &sys::Arch, linkmode: ld::LinkMode, ldr: &loader::Loader, mutable tramp: &loader::SymbolBuilder, target: loader::Sym, offset: int64) {
    tramp.add_uint32(arch, 0x00000f97)
    tramp.add_uint32(arch, 0x000f8067)
    let (mutable r, _) = tramp.add_rel(objabi::R_RISCV_CALL)
    r.reloc.set_siz(8)
    r.set_sym(target)
    r.reloc.set_add(offset)
}

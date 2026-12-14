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

// Translated from go1.27.5 src/cmd/link/internal/arm64/asm.go
module arm64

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
    o(0x90000000)
    o(0x91000000)
    let (mutable rel, _) = initfunc.add_rel(objabi::R_ADDRARM64)
    rel.reloc.set_off(0)
    rel.reloc.set_siz(8)
    rel.set_sym(ctxt.moduledata)
    o(0x14000000)
    let (mutable rel2, _) = initfunc.add_rel(objabi::R_CALLARM64)
    rel2.reloc.set_off(8)
    rel2.reloc.set_siz(4)
    rel2.set_sym(addmoduledata)
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    const PCREL = 1
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_PREL32 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_AARCH64_PREL32 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in pcrel", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + 4)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_PREL64 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_AARCH64_PREL64 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in pcrel", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + 8)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_CALL26 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_JUMP26 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in callarm64", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLARM64)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_ADR_GOT_PAGE as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_LD64_GOT_LO12_NC as objabi::RelocType) => {
            if targ_type != sym::SDYNIMPORT {
            }
            ld::add_got_sym(target, ldr, syms, targ, elf::R_AARCH64_GLOB_DAT as uint32)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_GOT)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_ADR_PREL_PG_HI21 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_ADD_ABS_LO12_NC as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_PCREL)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_ABS64 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_AARCH64_ABS64 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            if target.is_pie() and target.is_internal() {
                break
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_LDST8_ABS_LO12_NC as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_LDST8)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_LDST16_ABS_LO12_NC as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_LDST16)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_LDST32_ABS_LO12_NC as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_LDST32)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_LDST64_ABS_LO12_NC as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_LDST64)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_LDST128_ABS_LO12_NC as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_LDST128)
            return true
        }
        objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_UNSIGNED * 2 => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            if target.is_pie() and target.is_internal() {
                break
            }
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected reloc for dynamic symbol %s", ldr.sym_name(targ))
            }
            return true
        }
        objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_SUBTRACTOR * 2 => {
            let (outer, off) = ld::fold_sub_symbol_offset(ldr, targ)
            if outer != s {
                ldr.errorf(s, "unsupported ARM64_RELOC_SUBTRACTOR reloc: target %s, outer %s", ldr.sym_name(targ), ldr.sym_name(outer))
                break
            }
            let mutable su = ldr.make_symbol_updater(s)
            let mutable relocs = su.relocs()
            if r_idx + 1 >= relocs.count() or relocs.at(r_idx + 1).type() != objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_UNSIGNED * 2 or relocs.at(r_idx + 1).reloc.off() != r.reloc.off() {
                ldr.errorf(s, "unexpected ARM64_RELOC_SUBTRACTOR reloc, must be followed by ARM64_RELOC_UNSIGNED at same offset")
                break
            }
            su.set_reloc_type(r_idx + 1, objabi::R_PCREL)
            su.set_reloc_add(r_idx + 1, r.reloc.add() + (r.reloc.off() as int64) + (r.reloc.siz() as int64) - off)
            su.set_reloc_siz(r_idx, 0)
            return true
        }
        objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_BRANCH26 * 2 + PCREL => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLARM64)
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                su.set_reloc_sym(r_idx, syms.plt)
                su.set_reloc_add(r_idx, ldr.sym_plt(targ) as int64)
            }
            return true
        }
        objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_PAGE21 * 2 + PCREL | objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_PAGEOFF12 * 2 => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_PCREL)
            return true
        }
        objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_GOT_LOAD_PAGE21 * 2 + PCREL | objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_GOT_LOAD_PAGEOFF12 * 2 => {
            if targ_type != sym::SDYNIMPORT {
                let data = ldr.data(s)
                let off = r.reloc.off()
                if (off + 3) as integer >= data.length() {
                    ldr.errorf(s, "unexpected GOT_LOAD reloc for non-dynamic symbol %s", ldr.sym_name(targ))
                    return false
                }
                let mutable o = target.arch.byte_order.uint32(data[off..])
                let mutable su = ldr.make_symbol_updater(s)
                when {
                    (o >> 24) & 0x9f == 0x90 => {
                    }
                    o >> 24 == 0xf9 => {
                        o = (0x91 << 24) | (o & ((1 << 22) - 1))
                        su.make_writable()
                        su.set_uint32(target.arch, off as int64, o)
                    }
                    _ => {
                        ldr.errorf(s, "unexpected GOT_LOAD reloc for non-dynamic symbol %s", ldr.sym_name(targ))
                        return false
                    }
                }
                su.set_reloc_type(r_idx, objabi::R_ARM64_PCREL)
                return true
            }
            ld::add_got_sym(target, ldr, syms, targ, 0)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ARM64_GOT)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, ldr.sym_got(targ) as int64)
            return true
        }
        objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_POINTER_TO_GOT * 2 + PCREL => {
            if targ_type != sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected GOT reloc for non-dynamic symbol %s", ldr.sym_name(targ))
            }
            ld::add_got_sym(target, ldr, syms, targ, 0)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64) + (ldr.sym_got(targ) as int64))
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
        objabi::R_CALLARM64 => {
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
        objabi::R_ADDRARM64 => {
            if targ_type == sym::SDYNIMPORT and ldr.sym_type(s).is_text() and target.is_darwin() {
                if r.reloc.add() != 0 {
                    ldr.errorf(s, "unexpected nonzero addend for dynamic symbol %s", ldr.sym_name(targ))
                    return false
                }
                let mutable su = ldr.make_symbol_updater(s)
                let data = ldr.data(s)
                let off = r.reloc.off()
                if (off + 8) as integer > data.length() {
                    ldr.errorf(s, "unexpected R_ADDRARM64 reloc for dynamic symbol %s", ldr.sym_name(targ))
                    return false
                }
                let mutable o = target.arch.byte_order.uint32(data[off + 4..])
                if o >> 24 == 0x91 {
                    o = (0xf9 << 24) | (1 << 22) | (o & ((1 << 22) - 1))
                    su.make_writable()
                    su.set_uint32(target.arch, (off + 4) as int64, o)
                    if target.is_internal() {
                        ld::add_got_sym(target, ldr, syms, targ, 0)
                        su.set_reloc_sym(r_idx, syms.got)
                        su.set_reloc_add(r_idx, ldr.sym_got(targ) as int64)
                        su.set_reloc_type(r_idx, objabi::R_ARM64_PCREL_LDST64)
                    } else {
                        su.set_reloc_type(r_idx, objabi::R_ARM64_GOTPCREL)
                    }
                    return true
                }
                ldr.errorf(s, "unexpected R_ADDRARM64 reloc for dynamic symbol %s", ldr.sym_name(targ))
            }
        }
        objabi::R_ADDR => {
            if ldr.sym_type(s).is_text() and target.is_elf_inner() {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_AARCH64_GLOB_DAT as uint32)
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
                {
                    let t = ldr.sym_type(s)
                    if not t.is_data() and not t.is_rodata() {
                        break
                    }
                }
            }
            if target.is_elf_inner() {
                let mutable rela = ldr.make_symbol_updater(syms.rela)
                rela.add_addr_plus(target.arch, s, r.reloc.off() as int64)
                if r.reloc.siz() == 8 {
                    rela.add_uint64(target.arch, elf::r_info(0, elf::R_AARCH64_RELATIVE as uint32))
                } else {
                    ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
                }
                rela.add_addr_plus(target.arch, targ, r.reloc.add())
                return true
            }
            if target.is_darwin() {
                if targ_type == sym::SDYNIMPORT {
                    ld::macho_add_bind(s, r.reloc.off() as int64, targ)
                } else {
                    ld::macho_add_rebase(s, r.reloc.off() as int64)
                }
                return true
            }
        }
        objabi::R_ARM64_GOTPCREL => {
            if target.is_external() {
                return true
            }
            if targ_type != sym::SDYNIMPORT {
                ldr.errorf(s, "R_ARM64_GOTPCREL target is not SDYNIMPORT symbol: %v", ldr.sym_name(targ))
            }
            if r.reloc.add() != 0 {
                ldr.errorf(s, "R_ARM64_GOTPCREL with non-zero addend (%v)", r.reloc.add())
            }
            if target.is_elf_inner() {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_AARCH64_GLOB_DAT as uint32)
            } else {
                ld::add_got_sym(target, ldr, syms, targ, 0)
            }
            let mutable su = ldr.make_symbol_updater(s)
            r.set_type(objabi::R_ARM64_GOT)
            r.reloc.set_siz(4)
            r.set_sym(syms.got)
            r.reloc.set_add(ldr.sym_got(targ) as int64)
            let (mutable r2, _) = su.add_rel(objabi::R_ARM64_GOT)
            r2.reloc.set_siz(4)
            r2.reloc.set_off(r.reloc.off() + 4)
            r2.set_sym(syms.got)
            r2.reloc.set_add(ldr.sym_got(targ) as int64)
            return true
        }
    }
    return false
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    out.write64(sectoff as uint64)
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    let siz = r.size
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            when siz is {
                4 => {
                    out.write64((elf::R_AARCH64_ABS32 as uint64) | ((elfsym as uint64) << 32))
                }
                8 => {
                    out.write64((elf::R_AARCH64_ABS64 as uint64) | ((elfsym as uint64) << 32))
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_ADDRARM64 => {
            out.write64((elf::R_AARCH64_ADR_PREL_PG_HI21 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
            out.write64((sectoff + 4) as uint64)
            out.write64((elf::R_AARCH64_ADD_ABS_LO12_NC as uint64) | ((elfsym as uint64) << 32))
        }
        objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 => {
            out.write64((elf::R_AARCH64_ADR_PREL_PG_HI21 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
            out.write64((sectoff + 4) as uint64)
            let mutable ldst_type: elf::R_AARCH64 = 0
            when r.type is {
                objabi::R_ARM64_PCREL_LDST8 => {
                    ldst_type = elf::R_AARCH64_LDST8_ABS_LO12_NC
                }
                objabi::R_ARM64_PCREL_LDST16 => {
                    ldst_type = elf::R_AARCH64_LDST16_ABS_LO12_NC
                }
                objabi::R_ARM64_PCREL_LDST32 => {
                    ldst_type = elf::R_AARCH64_LDST32_ABS_LO12_NC
                }
                objabi::R_ARM64_PCREL_LDST64 => {
                    ldst_type = elf::R_AARCH64_LDST64_ABS_LO12_NC
                }
            }
            out.write64((ldst_type as uint64) | ((elfsym as uint64) << 32))
        }
        objabi::R_ARM64_TLS_LE => {
            out.write64((elf::R_AARCH64_TLSLE_MOVW_TPREL_G0 as uint64) | ((elfsym as uint64) << 32))
        }
        objabi::R_ARM64_TLS_IE => {
            out.write64((elf::R_AARCH64_TLSIE_ADR_GOTTPREL_PAGE21 as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
            out.write64((sectoff + 4) as uint64)
            out.write64((elf::R_AARCH64_TLSIE_LD64_GOTTPREL_LO12_NC as uint64) | ((elfsym as uint64) << 32))
        }
        objabi::R_ARM64_GOTPCREL => {
            out.write64((elf::R_AARCH64_ADR_GOT_PAGE as uint64) | ((elfsym as uint64) << 32))
            out.write64(r.xadd as uint64)
            out.write64((sectoff + 4) as uint64)
            out.write64((elf::R_AARCH64_LD64_GOT_LO12_NC as uint64) | ((elfsym as uint64) << 32))
        }
        objabi::R_CALLARM64 => {
            if siz != 4 {
                return false
            }
            out.write64((elf::R_AARCH64_CALL26 as uint64) | ((elfsym as uint64) << 32))
        }
        _ => {
            return false
        }
    }
    out.write64(r.xadd as uint64)
    return true
}

// sign-extends from 21, 24-bit.
function signext21(x: int64) -> int64 {
    return (x << (64 - 21)) >> (64 - 21)
}

function signext24(x: int64) -> int64 {
    return (x << (64 - 24)) >> (64 - 24)
}

function machoreloc1(arch: &sys::Arch, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, sectoff: int64) -> boolean {
    let mutable v: uint32 = 0
    let mutable rs = r.xsym
    let rt = r.type
    let mutable siz = r.size
    let mutable xadd = r.xadd
    if xadd != signext24(xadd) and rt != objabi::R_ADDR {
        let label = ldr.lookup(offset_label_name(ldr, rs, xadd / MACHO_RELOC_LIMIT * MACHO_RELOC_LIMIT), ldr.sym_version(rs))
        if label != 0 {
            xadd = ldr.sym_value(rs) + xadd - ldr.sym_value(label)
            rs = label
        }
        if xadd != signext24(xadd) {
            ldr.errorf(s, "internal error: relocation addend overflow: %s+0x%x", ldr.sym_name(rs), xadd)
        }
    }
    if rt == objabi::R_CALLARM64 and xadd != 0 {
        let label = ldr.lookup(offset_label_name(ldr, rs, xadd), ldr.sym_version(rs))
        if label != 0 {
            xadd = ldr.sym_value(rs) + xadd - ldr.sym_value(label)
            rs = label
        }
    }
    if not ldr.sym_type(s).is_dwarf() {
        if ldr.sym_dynid(rs) < 0 {
            ldr.errorf(s, "reloc %d (%s) to non-macho symbol %s type=%d (%s)", rt, sym::reloc_name(arch, rt), ldr.sym_name(rs), ldr.sym_type(rs), ldr.sym_type(rs))
            return false
        }
        v = ldr.sym_dynid(rs) as uint32
        v |= 1 << 27
    } else {
        v = ldr.sym_sect(rs).extnum as uint32
        if v == 0 {
            ldr.errorf(s, "reloc %d (%s) to symbol %s in non-macho section %s type=%d (%s)", rt, sym::reloc_name(arch, rt), ldr.sym_name(rs), ldr.sym_sect(rs).name, ldr.sym_type(rs), ldr.sym_type(rs))
            return false
        }
    }
    when rt is {
        objabi::R_ADDR => {
            v |= ld::MACHO_ARM64_RELOC_UNSIGNED << 28
        }
        objabi::R_CALLARM64 => {
            if xadd != 0 {
                ldr.errorf(s, "unexpected non-zero addend: %s+%d", ldr.sym_name(rs), xadd)
            }
            v |= 1 << 24
            v |= ld::MACHO_ARM64_RELOC_BRANCH26 << 28
        }
        objabi::R_ADDRARM64 | objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 => {
            siz = 4
            if r.xadd != 0 {
                out.write32((sectoff + 4) as uint32)
                out.write32((ld::MACHO_ARM64_RELOC_ADDEND << 28) | (2 << 25) | ((xadd & 0xffffff) as uint32))
            }
            out.write32((sectoff + 4) as uint32)
            out.write32(v | (ld::MACHO_ARM64_RELOC_PAGEOFF12 << 28) | (2 << 25))
            if r.xadd != 0 {
                out.write32(sectoff as uint32)
                out.write32((ld::MACHO_ARM64_RELOC_ADDEND << 28) | (2 << 25) | ((xadd & 0xffffff) as uint32))
            }
            v |= 1 << 24
            v |= ld::MACHO_ARM64_RELOC_PAGE21 << 28
        }
        objabi::R_ARM64_GOTPCREL => {
            siz = 4
            if r.xadd != 0 {
                out.write32((sectoff + 4) as uint32)
                out.write32((ld::MACHO_ARM64_RELOC_ADDEND << 28) | (2 << 25) | ((xadd & 0xffffff) as uint32))
            }
            out.write32((sectoff + 4) as uint32)
            out.write32(v | (ld::MACHO_ARM64_RELOC_GOT_LOAD_PAGEOFF12 << 28) | (2 << 25))
            if r.xadd != 0 {
                out.write32(sectoff as uint32)
                out.write32((ld::MACHO_ARM64_RELOC_ADDEND << 28) | (2 << 25) | ((xadd & 0xffffff) as uint32))
            }
            v |= 1 << 24
            v |= ld::MACHO_ARM64_RELOC_GOT_LOAD_PAGE21 << 28
        }
        _ => {
            return false
        }
    }
    when siz is {
        1 => {
            v |= 0 << 25
        }
        2 => {
            v |= 1 << 25
        }
        4 => {
            v |= 2 << 25
        }
        8 => {
            v |= 3 << 25
        }
        _ => {
            return false
        }
    }
    out.write32(sectoff as uint32)
    out.write32(v)
    return true
}

function pereloc1(arch: &sys::Arch, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, sectoff: int64) -> boolean {
    let mutable rs = r.xsym
    let rt = r.type
    if (rt == objabi::R_ADDRARM64 or rt == objabi::R_ARM64_PCREL_LDST8 or rt == objabi::R_ARM64_PCREL_LDST16 or rt == objabi::R_ARM64_PCREL_LDST32 or rt == objabi::R_ARM64_PCREL_LDST64) and r.xadd != signext21(r.xadd) {
        let label = ldr.lookup(offset_label_name(ldr, rs, r.xadd / PE_RELOC_LIMIT * PE_RELOC_LIMIT), ldr.sym_version(rs))
        if label == 0 {
            ldr.errorf(s, "invalid relocation: %v %s+0x%x", rt, ldr.sym_name(rs), r.xadd)
            return false
        }
        rs = label
    }
    if rt == objabi::R_CALLARM64 and r.xadd != 0 {
        let label = ldr.lookup(offset_label_name(ldr, rs, r.xadd), ldr.sym_version(rs))
        if label == 0 {
            ldr.errorf(s, "invalid relocation: %v %s+0x%x", rt, ldr.sym_name(rs), r.xadd)
            return false
        }
        rs = label
    }
    let symdynid = ldr.sym_dynid(rs)
    if symdynid < 0 {
        ldr.errorf(s, "reloc %d (%s) to non-coff symbol %s type=%d (%s)", rt, sym::reloc_name(arch, rt), ldr.sym_name(rs), ldr.sym_type(rs), ldr.sym_type(rs))
        return false
    }
    when rt is {
        objabi::R_DWARFSECREF => {
            out.write32(sectoff as uint32)
            out.write32(symdynid as uint32)
            out.write16(ld::IMAGE_REL_ARM64_SECREL)
        }
        objabi::R_ADDR => {
            out.write32(sectoff as uint32)
            out.write32(symdynid as uint32)
            if r.size == 8 {
                out.write16(ld::IMAGE_REL_ARM64_ADDR64)
            } else {
                out.write16(ld::IMAGE_REL_ARM64_ADDR32)
            }
        }
        objabi::R_PEIMAGEOFF => {
            out.write16(ld::IMAGE_REL_ARM64_ADDR32_NB)
        }
        objabi::R_ADDRARM64 => {
            out.write32(sectoff as uint32)
            out.write32(symdynid as uint32)
            out.write16(ld::IMAGE_REL_ARM64_PAGEBASE_REL21)
            out.write32((sectoff + 4) as uint32)
            out.write32(symdynid as uint32)
            out.write16(ld::IMAGE_REL_ARM64_PAGEOFFSET_12_A)
        }
        objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 => {
            out.write32(sectoff as uint32)
            out.write32(symdynid as uint32)
            out.write16(ld::IMAGE_REL_ARM64_PAGEBASE_REL21)
            out.write32((sectoff + 4) as uint32)
            out.write32(symdynid as uint32)
            out.write16(ld::IMAGE_REL_ARM64_PAGEOFFSET_12_L)
        }
        objabi::R_CALLARM64 => {
            out.write32(sectoff as uint32)
            out.write32(symdynid as uint32)
            out.write16(ld::IMAGE_REL_ARM64_BRANCH26)
        }
        _ => {
            return false
        }
    }
    return true
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, mutable val: int64) -> (int64, integer, boolean) {
    const NO_EXT_RELOC = 0
    const IS_OK = true
    let rs = r.sym()
    if target.is_external() {
        let mutable n_ext_reloc = 0
        {
            let rt = r.type()
            when rt is {
                objabi::R_ARM64_GOTPCREL | objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 | objabi::R_ADDRARM64 => {
                    let (rs, off) = ld::fold_sub_symbol_offset(ldr, rs)
                    let xadd = r.reloc.add() + off
                    let rst = ldr.sym_type(rs)
                    if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and ldr.sym_sect(rs) == nil {
                        ldr.errorf(s, "missing section for %s", ldr.sym_name(rs))
                    }
                    n_ext_reloc = 2
                    if target.is_darwin() and xadd != 0 {
                        n_ext_reloc = 4
                    }
                    if target.is_windows() {
                        let mutable o0: uint32 = 0
                        let mutable o1: uint32 = 0
                        if target.is_big_endian() {
                            o0 = (val >> 32) as uint32
                            o1 = val as uint32
                        } else {
                            o0 = val as uint32
                            o1 = (val >> 32) as uint32
                        }
                        let xadd = xadd as uint32
                        o0 |= ((xadd & 3) << 29) | ((xadd & 0xffffc) << 3)
                        when rt is {
                            objabi::R_ARM64_PCREL_LDST8 | objabi::R_ADDRARM64 => {
                                o1 |= (xadd & 0xfff) << 10
                            }
                            objabi::R_ARM64_PCREL_LDST16 => {
                                if xadd & 0x1 != 0 {
                                    ldr.errorf(s, "offset for 16-bit load/store has unaligned value %d", xadd & 0xfff)
                                }
                                o1 |= ((xadd & 0xfff) >> 1) << 10
                            }
                            objabi::R_ARM64_PCREL_LDST32 => {
                                if xadd & 0x3 != 0 {
                                    ldr.errorf(s, "offset for 32-bit load/store has unaligned value %d", xadd & 0xfff)
                                }
                                o1 |= ((xadd & 0xfff) >> 2) << 10
                            }
                            objabi::R_ARM64_PCREL_LDST64 => {
                                if xadd & 0x7 != 0 {
                                    ldr.errorf(s, "offset for 64-bit load/store has unaligned value %d", xadd & 0xfff)
                                }
                                o1 |= ((xadd & 0xfff) >> 3) << 10
                            }
                        }
                        if target.is_big_endian() {
                            val = ((o0 as int64) << 32) | (o1 as int64)
                        } else {
                            val = ((o1 as int64) << 32) | (o0 as int64)
                        }
                    }
                    return (val, n_ext_reloc, IS_OK)
                }
                objabi::R_CALLARM64 => {
                    n_ext_reloc = 1
                    return (val, n_ext_reloc, IS_OK)
                }
                objabi::R_ARM64_TLS_LE => {
                    n_ext_reloc = 1
                    return (val, n_ext_reloc, IS_OK)
                }
                objabi::R_ARM64_TLS_IE => {
                    n_ext_reloc = 2
                    return (val, n_ext_reloc, IS_OK)
                }
                objabi::R_ADDR => {
                    if target.is_windows() and r.reloc.add() != 0 {
                        if r.reloc.siz() == 8 {
                            val = r.reloc.add()
                        } else if target.is_big_endian() {
                            val = (val as uint32 as int64) | (r.reloc.add() << 32)
                        } else {
                            val = ((val >> 32) << 32) | (r.reloc.add() as uint32 as int64)
                        }
                        return (val, 1, true)
                    }
                }
                _ => {
                }
            }
        }
    }
    {
        let rt = r.type()
        when rt is {
            objabi::R_ADDRARM64 | objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 => {
                let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                if t >= 1 << 32 or t < -1 << 32 {
                    ldr.errorf(s, "program too large, address relocation distance = %d", t)
                }
                let mutable o0: uint32 = 0
                let mutable o1: uint32 = 0
                if target.is_big_endian() {
                    o0 = (val >> 32) as uint32
                    o1 = val as uint32
                } else {
                    o0 = val as uint32
                    o1 = (val >> 32) as uint32
                }
                o0 |= ((((t >> 12) & 3) as uint32) << 29) | ((((t >> 12 >> 2) & 0x7ffff) as uint32) << 5)
                when rt is {
                    objabi::R_ARM64_PCREL_LDST8 | objabi::R_ADDRARM64 => {
                        o1 |= ((t & 0xfff) as uint32) << 10
                    }
                    objabi::R_ARM64_PCREL_LDST16 => {
                        if t & 0x1 != 0 {
                            ldr.errorf(s, "offset for 16-bit load/store has unaligned value %d", t & 0xfff)
                        }
                        o1 |= (((t & 0xfff) as uint32) >> 1) << 10
                    }
                    objabi::R_ARM64_PCREL_LDST32 => {
                        if t & 0x3 != 0 {
                            ldr.errorf(s, "offset for 32-bit load/store has unaligned value %d", t & 0xfff)
                        }
                        o1 |= (((t & 0xfff) as uint32) >> 2) << 10
                    }
                    objabi::R_ARM64_PCREL_LDST64 => {
                        if t & 0x7 != 0 {
                            ldr.errorf(s, "offset for 64-bit load/store has unaligned value %d", t & 0xfff)
                        }
                        o1 |= (((t & 0xfff) as uint32) >> 3) << 10
                    }
                }
                if target.is_big_endian() {
                    return (((o0 as int64) << 32) | (o1 as int64), NO_EXT_RELOC, true)
                }
                return (((o1 as int64) << 32) | (o0 as int64), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_TLS_LE => {
                if target.is_darwin() {
                    ldr.errorf(s, "TLS reloc on unsupported OS %v", target.head_type)
                }
                let v = ldr.sym_value(rs) + ((2 * target.arch.ptr_size) as int64)
                if v < 0 or v >= 32678 {
                    ldr.errorf(s, "TLS offset out of range %d", v)
                }
                return (val | (v << 5), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_TLS_IE => {
                if target.is_pie() and target.is_elf_inner() {
                    if not target.is_linux() {
                        ldr.errorf(s, "TLS reloc on unsupported OS %v", target.head_type)
                    }
                    let v = ldr.sym_addr(rs) + ((2 * target.arch.ptr_size) as int64) + r.reloc.add()
                    if v < 0 or v >= 32678 {
                        ldr.errorf(s, "TLS offset out of range %d", v)
                    }
                    let mutable o0: uint32 = 0
                    let mutable o1: uint32 = 0
                    if target.is_big_endian() {
                        o0 = (val >> 32) as uint32
                        o1 = val as uint32
                    } else {
                        o0 = val as uint32
                        o1 = (val >> 32) as uint32
                    }
                    o0 = 0xd2a00000 | (o0 & 0x1f) | ((((v >> 16) & 0xffff) as uint32) << 5)
                    if v & 3 != 0 {
                        ldr.errorf(s, "invalid address: %x for relocation type: R_AARCH64_TLSIE_LD64_GOTTPREL_LO12_NC", v)
                    }
                    o1 = 0xf2800000 | (o1 & 0x1f) | (((v & 0xffff) as uint32) << 5)
                    if target.is_big_endian() {
                        return (((o0 as int64) << 32) | (o1 as int64), NO_EXT_RELOC, IS_OK)
                    }
                    return (((o1 as int64) << 32) | (o0 as int64), NO_EXT_RELOC, IS_OK)
                } else {
                    log::fatalf("cannot handle R_ARM64_TLS_IE (sym %s) when linking internally", ldr.sym_name(s))
                }
            }
            objabi::R_CALLARM64 => {
                let mutable t: int64 = 0
                if ldr.sym_type(rs) == sym::SDYNIMPORT {
                    t = ldr.sym_addr(syms.plt) + r.reloc.add() - (ldr.sym_value(s) + (r.reloc.off() as int64))
                } else {
                    t = ldr.sym_addr(rs) + r.reloc.add() - (ldr.sym_value(s) + (r.reloc.off() as int64))
                }
                if t >= 1 << 27 or t < -1 << 27 {
                    ldr.errorf(s, "program too large, call relocation distance = %d", t)
                }
                return (val | ((t >> 2) & 0x03ffffff), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_GOT => {
                if (val >> 24) & 0x9f == 0x90 {
                    let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                    if t >= 1 << 32 or t < -1 << 32 {
                        ldr.errorf(s, "program too large, address relocation distance = %d", t)
                    }
                    let mutable o0: uint32 = 0
                    o0 |= ((((t >> 12) & 3) as uint32) << 29) | ((((t >> 12 >> 2) & 0x7ffff) as uint32) << 5)
                    return (val | (o0 as int64), NO_EXT_RELOC, IS_OK)
                } else if val >> 24 == 0xf9 {
                    let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                    if t & 7 != 0 {
                        ldr.errorf(s, "invalid address: %x for relocation type: R_AARCH64_LD64_GOT_LO12_NC", t)
                    }
                    let mutable o1: uint32 = 0
                    o1 |= ((t & 0xfff) as uint32) << (10 - 3)
                    return (val | (o1 as uint64 as int64), NO_EXT_RELOC, IS_OK)
                } else {
                    ldr.errorf(s, "unsupported instruction for %x R_GOTARM64", val)
                }
            }
            objabi::R_ARM64_PCREL => {
                if (val >> 24) & 0x9f == 0x90 {
                    let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                    if t >= 1 << 32 or t < -1 << 32 {
                        ldr.errorf(s, "program too large, address relocation distance = %d", t)
                    }
                    let o0 = ((((t >> 12) & 3) as uint32) << 29) | ((((t >> 12 >> 2) & 0x7ffff) as uint32) << 5)
                    if target.is_windows() {
                        val &= ~((3 << 29) | (0x7ffff << 5))
                    }
                    return (val | (o0 as int64), NO_EXT_RELOC, IS_OK)
                } else if (val >> 24) & 0x9f == 0x91 {
                    let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                    let o1 = ((t & 0xfff) as uint32) << 10
                    if target.is_windows() {
                        val &= ~(0xfff << 10)
                    }
                    return (val | (o1 as int64), NO_EXT_RELOC, IS_OK)
                } else if (val >> 24) & 0x3b == 0x39 {
                    let mutable shift = (val as uint32) >> 30
                    if shift == 0 and (val >> 20) & 0x048 == 0x048 {
                        shift = 4
                    }
                    let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                    if t & ((1 << shift) - 1) != 0 {
                        ldr.errorf(s, "invalid address: %x for relocation type: ARM64_RELOC_PAGEOFF12", t)
                    }
                    let o1 = (((t & 0xfff) as uint32) >> shift) << 10
                    if target.is_windows() {
                        val &= ~(0xfff << 10)
                    }
                    return (val | (o1 as int64), NO_EXT_RELOC, IS_OK)
                } else {
                    ldr.errorf(s, "unsupported instruction for %x R_ARM64_PCREL", val)
                }
            }
            objabi::R_ARM64_LDST8 => {
                let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                let o0 = ((t & 0xfff) as uint32) << 10
                return (val | (o0 as int64), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_LDST16 => {
                let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                if t & 1 != 0 {
                    ldr.errorf(s, "invalid address: %x for relocation type: R_AARCH64_LDST16_ABS_LO12_NC", t)
                }
                let o0 = (((t & 0xfff) as uint32) >> 1) << 10
                return (val | (o0 as int64), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_LDST32 => {
                let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                if t & 3 != 0 {
                    ldr.errorf(s, "invalid address: %x for relocation type: R_AARCH64_LDST32_ABS_LO12_NC", t)
                }
                let o0 = (((t & 0xfff) as uint32) >> 2) << 10
                return (val | (o0 as int64), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_LDST64 => {
                let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                if t & 7 != 0 {
                    ldr.errorf(s, "invalid address: %x for relocation type: R_AARCH64_LDST64_ABS_LO12_NC", t)
                }
                let o0 = (((t & 0xfff) as uint32) >> 3) << 10
                return (val | (o0 as int64), NO_EXT_RELOC, true)
            }
            objabi::R_ARM64_LDST128 => {
                let t = ldr.sym_addr(rs) + r.reloc.add() - ((ldr.sym_value(s) + (r.reloc.off() as int64)) & ~0xfff)
                if t & 15 != 0 {
                    ldr.errorf(s, "invalid address: %x for relocation type: R_AARCH64_LDST128_ABS_LO12_NC", t)
                }
                let o0 = (((t & 0xfff) as uint32) >> 4) << 10
                return (val | (o0 as int64), NO_EXT_RELOC, true)
            }
        }
    }
    return (val, 0, false)
}

function archrelocvariant(_: &ld::Target, _: &loader::Loader, _: loader::Reloc, _: sym::RelocVariant, _: loader::Sym, _: int64, _: [byte]) -> int64 {
    log::fatalf("unexpected relocation variant")
    return -1
}

function extreloc(target: &ld::Target, ldr: &loader::Loader, r: loader::Reloc, s: loader::Sym) -> (loader::ExtReloc, boolean) {
    {
        let rt = r.type()
        when rt is {
            objabi::R_ARM64_GOTPCREL | objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 | objabi::R_ADDRARM64 => {
                let rr = ld::extreloc_via_outer_sym(ldr, r, s)
                return (rr, true)
            }
            objabi::R_CALLARM64 | objabi::R_ARM64_TLS_LE | objabi::R_ARM64_TLS_IE => {
                return (ld::extreloc_simple(ldr, r), true)
            }
        }
    }
    return (loader::ExtReloc {}, false)
}

function elfsetupplt(mutable ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable gotplt: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() == 0 {
        plt.add_uint32(ctxt.target.arch, 0xa9bf7bf0)
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 16, objabi::R_ARM64_GOT, 4)
        plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x90000010)
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 16, objabi::R_ARM64_GOT, 4)
        plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0xf9400211)
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 16, objabi::R_ARM64_PCREL, 4)
        plt.set_uint32(ctxt.target.arch, plt.size() - 4, 0x91000210)
        plt.add_uint32(ctxt.target.arch, 0xd61f0220)
        plt.add_uint32(ctxt.target.arch, 0xd503201f)
        plt.add_uint32(ctxt.target.arch, 0xd503201f)
        plt.add_uint32(ctxt.target.arch, 0xd503201f)
        if gotplt.size() != 0 {
            ctxt.errorf(gotplt.sym(), "got.plt is not empty at the very beginning")
        }
        gotplt.add_addr_plus(ctxt.target.arch, dynamic, 0)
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
        plt.set_uint32(target.arch, plt.size() - 4, 0x90000010)
        let mutable relocs = plt.relocs()
        plt.set_reloc_type(relocs.count() - 1, objabi::R_ARM64_GOT)
        plt.add_addr_plus4(target.arch, gotplt.sym(), gotplt.size())
        plt.set_uint32(target.arch, plt.size() - 4, 0xf9400211)
        relocs = plt.relocs()
        plt.set_reloc_type(relocs.count() - 1, objabi::R_ARM64_GOT)
        plt.add_addr_plus4(target.arch, gotplt.sym(), gotplt.size())
        plt.set_uint32(target.arch, plt.size() - 4, 0x91000210)
        relocs = plt.relocs()
        plt.set_reloc_type(relocs.count() - 1, objabi::R_ARM64_PCREL)
        plt.add_uint32(target.arch, 0xd61f0220)
        gotplt.add_addr_plus(target.arch, plt.sym(), 0)
        rela.add_addr_plus(target.arch, gotplt.sym(), gotplt.size() - 8)
        let s_dynid = ldr.sym_dynid(s)
        rela.add_uint64(target.arch, elf::r_info(s_dynid as uint32, elf::R_AARCH64_JUMP_SLOT as uint32))
        rela.add_uint64(target.arch, 0)
        ldr.set_plt(s, (plt.size() - 16) as int32)
    } else if target.is_darwin() {
        ld::add_got_sym(target, ldr, syms, s, 0)
        let s_dynid = ldr.sym_dynid(s)
        let mutable lep = ldr.make_symbol_updater(syms.link_edit_plt)
        lep.add_uint32(target.arch, s_dynid as uint32)
        let mutable plt = ldr.make_symbol_updater(syms.plt)
        ldr.set_plt(s, plt.size() as int32)
        plt.add_uint32(target.arch, 0x90000010)
        let (mutable r, _) = plt.add_rel(objabi::R_ARM64_GOT)
        r.reloc.set_off((plt.size() - 4) as int32)
        r.reloc.set_siz(4)
        r.set_sym(syms.got)
        r.reloc.set_add(ldr.sym_got(s) as int64)
        plt.add_uint32(target.arch, 0xf9400211)
        (r, _) = plt.add_rel(objabi::R_ARM64_GOT)
        r.reloc.set_off((plt.size() - 4) as int32)
        r.reloc.set_siz(4)
        r.set_sym(syms.got)
        r.reloc.set_add(ldr.sym_got(s) as int64)
        plt.add_uint32(target.arch, 0xd61f0220)
    } else {
        ldr.errorf(s, "addpltsym: unsupported binary format")
    }
}

const MACHO_RELOC_LIMIT = 1 << 23

const PE_RELOC_LIMIT = 1 << 20

function gensymlate(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    if (not ctxt.target.is_darwin() and not ctxt.target.is_windows()) or not ctxt.target.is_external() {
        return
    }
    let mutable limit = MACHO_RELOC_LIMIT as int64
    if ctxt.target.is_windows() {
        limit = PE_RELOC_LIMIT
    }
    let add_label_syms = function(s: loader::Sym, limit: int64, sz: int64) {
        if ldr.sym_sect(s) == nil {
            log::fatalf("gensymlate: symbol %s has no section (type=%v)", ldr.sym_name(s), ldr.sym_type(s))
        }
        let v = ldr.sym_value(s)
        {
            let mutable off = limit
            while off < sz {
                let p = ldr.lookup_or_create_sym(offset_label_name(ldr, s, off), ldr.sym_version(s))
                ldr.set_attr_reachable(p, true)
                ldr.set_sym_value(p, v + off)
                ldr.set_sym_sect(p, ldr.sym_sect(s))
                if ctxt.target.is_darwin() {
                    ld::add_macho_sym(ldr, p)
                } else if ctxt.target.is_windows() {
                    ld::add_pe_label_sym(ldr, p)
                } else {
                    panic("missing case in gensymlate")
                }
                off += limit
            }
        }
    }
    if ctxt.target.is_darwin() {
        let mutable big = false
        for seg in ld::segments {
            if seg.length >= MACHO_RELOC_LIMIT {
                big = true
                break
            }
        }
        if not big {
            return
        }
    }
    {
        let mutable s = 1 as loader::Sym
        let n = ldr.n_sym() as loader::Sym
        while s < n {
            if not ldr.attr_reachable(s) {
                s += 1
                continue
            }
            let t = ldr.sym_type(s)
            if t.is_text() {
                s += 1
                continue
            }
            if t >= sym::SDWARFSECT {
                s += 1
                continue
            }
            if ldr.attr_special(s) or not ldr.top_level_sym(s) {
                s += 1
                continue
            }
            let sz = ldr.sym_size(s)
            if sz <= limit {
                s += 1
                continue
            }
            add_label_syms(s, limit, sz)
            s += 1
        }
    }
    for ss in ld::carrier_sym_by_type {
        if ss.sym != 0 and ss.size > limit {
            add_label_syms(ss.sym, limit, ss.size)
        }
    }
}

// offset_label_name returns the name of the "label" symbol used for a
// relocation targeting s+off. The label symbols is used on Darwin/Windows
// when external linking, so that the addend fits in a Mach-O/PE relocation.
function offset_label_name(mutable ldr: &loader::Loader, s: loader::Sym, off: int64) -> string {
    if (off >> 20) << 20 == off {
        return fmt::sprintf("%s+%dMB", ldr.sym_extname(s), off >> 20)
    }
    return fmt::sprintf("%s+%d", ldr.sym_extname(s), off)
}

// Convert the direct jump relocation r to refer to a trampoline if the target is too far.
function trampoline(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, ri: integer, rs: loader::Sym, s: loader::Sym) {
    let mutable relocs = ldr.relocs(s)
    let mutable r = relocs.at(ri)
    const PCREL = 1
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_CALL26 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_JUMP26 as objabi::RelocType) | objabi::MACHO_RELOC_OFFSET + ld::MACHO_ARM64_RELOC_BRANCH26 * 2 + PCREL => {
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
        objabi::R_CALLARM64 => {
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
    let o1 = 0x90000010 as uint32
    let o2 = 0x91000210 as uint32
    let o3 = 0xd61f0200 as uint32
    ctxt.target.arch.byte_order.put_uint32(p, o1)
    ctxt.target.arch.byte_order.put_uint32(p[4..], o2)
    ctxt.target.arch.byte_order.put_uint32(p[8..], o3)
    tramp.set_data(p)
    let (mutable r, _) = tramp.add_rel(objabi::R_ADDRARM64)
    r.reloc.set_siz(8)
    r.set_sym(target)
    r.reloc.set_add(offset)
}

// generate a trampoline to target+offset for a DYNIMPORT symbol via GOT.
function gentrampgot(ctxt: &ld::Link, ldr: &loader::Loader, mutable tramp: &loader::SymbolBuilder, target: loader::Sym) {
    tramp.set_size(12)
    let p = ([byte])::with_length(tramp.size())
    let o1 = 0x90000010 as uint32
    let o2 = 0xf9400210 as uint32
    let o3 = 0xd61f0200 as uint32
    ctxt.target.arch.byte_order.put_uint32(p, o1)
    ctxt.target.arch.byte_order.put_uint32(p[4..], o2)
    ctxt.target.arch.byte_order.put_uint32(p[8..], o3)
    tramp.set_data(p)
    let (mutable r, _) = tramp.add_rel(objabi::R_ARM64_GOTPCREL)
    r.reloc.set_siz(8)
    r.set_sym(target)
}

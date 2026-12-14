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

// Translated from go1.27.5 src/cmd/link/internal/s390x/asm.go
module s390x

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import log

// gentext generates assembly to append the local moduledata to the global
// moduledata linked list at initialization time. This is only done if the runtime
// is in a different module.
// <go.link.addmoduledata>:
// larl  %r2, <local.moduledata>
// jg    <runtime.addmoduledata@plt>
// undef
// The job of appending the moduledata is delegated to runtime.addmoduledata.
function gentext(ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    let (mutable initfunc, addmoduledata) = ld::prepare_addmoduledata(ctxt)
    if initfunc == nil {
        return
    }
    initfunc.add_uint8(0xc0)
    initfunc.add_uint8(0x20)
    initfunc.add_sym_ref(ctxt.target.arch, ctxt.moduledata, 6, objabi::R_PCREL, 4)
    let mutable r1 = initfunc.relocs()
    ldr.set_reloc_variant(initfunc.sym(), r1.count() - 1, sym::RV_390_DBL)
    initfunc.add_uint8(0xc0)
    initfunc.add_uint8(0xf4)
    initfunc.add_sym_ref(ctxt.target.arch, addmoduledata, 6, objabi::R_CALL, 4)
    let mutable r2 = initfunc.relocs()
    ldr.set_reloc_variant(initfunc.sym(), r2.count() - 1, sym::RV_390_DBL)
    initfunc.add_uint32(ctxt.target.arch, 0)
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_390_12 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_GOT12 as objabi::RelocType) => {
            ldr.errorf(s, "s390x 12-bit relocations have not been implemented (relocation type %d)", r.type() - objabi::ELF_RELOC_OFFSET)
            return false
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_8 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_16 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_32 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_64 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_390_nn relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            if target.is_pie() and target.is_internal() {
                break
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_PC16 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_PC32 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_PC64 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_390_PCnn relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in pcrel", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_GOT16 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_GOT32 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_GOT64 as objabi::RelocType) => {
            ldr.errorf(s, "unimplemented S390x relocation: %v", r.type() - objabi::ELF_RELOC_OFFSET)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_PLT16_DBL as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_PLT32_DBL as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_390_DBL)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64))
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                r.set_sym(syms.plt)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_PLT32 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_PLT64 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64))
            if targ_type == sym::SDYNIMPORT {
                addpltsym(target, ldr, syms, targ)
                r.set_sym(syms.plt)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_COPY as objabi::RelocType) => {
            ldr.errorf(s, "unimplemented S390x relocation: %v", r.type() - objabi::ELF_RELOC_OFFSET)
            return false
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_GLOB_DAT as objabi::RelocType) => {
            ldr.errorf(s, "unimplemented S390x relocation: %v", r.type() - objabi::ELF_RELOC_OFFSET)
            return false
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_JMP_SLOT as objabi::RelocType) => {
            ldr.errorf(s, "unimplemented S390x relocation: %v", r.type() - objabi::ELF_RELOC_OFFSET)
            return false
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_RELATIVE as objabi::RelocType) => {
            ldr.errorf(s, "unimplemented S390x relocation: %v", r.type() - objabi::ELF_RELOC_OFFSET)
            return false
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_GOTOFF as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_390_GOTOFF relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_GOTOFF)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_GOTPC as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            r.set_sym(syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_PC16_DBL as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_390_PC32_DBL as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_390_DBL)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64))
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_390_PCnnDBL relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_GOTPCDBL as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_390_DBL)
            r.set_sym(syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (r.reloc.siz() as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_390_GOTENT as objabi::RelocType) => {
            ld::add_got_sym(target, ldr, syms, targ, elf::R_390_GLOB_DAT as uint32)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_390_DBL)
            r.set_sym(syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64) + (r.reloc.siz() as int64))
            return true
        }
        _ => {
            if r.type() >= objabi::ELF_RELOC_OFFSET {
                ldr.errorf(s, "unexpected relocation type %d", r.type())
                return false
            }
        }
    }
    let mutable relocs = ldr.relocs(s)
    r = relocs.at(r_idx)
    when r.type() is {
        objabi::R_CALL | objabi::R_PCRELDBL => {
            if targ_type != sym::SDYNIMPORT {
                return true
            }
            if target.is_external() {
                return true
            }
            addpltsym(target, ldr, syms, targ)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_sym(r_idx, syms.plt)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
            return true
        }
        objabi::R_ADDR => {
            if ldr.sym_type(s).is_text() and target.is_elf_inner() {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_390_GLOB_DAT as uint32)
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
                    rela.add_uint64(target.arch, elf::r_info(0, elf::R_390_RELATIVE as uint32))
                } else {
                    ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
                }
                rela.add_addr_plus(target.arch, targ, r.reloc.add())
                return true
            }
        }
    }
    return targ_type != sym::SDYNIMPORT
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    out.write64(sectoff as uint64)
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    let siz = r.size
    when r.type is {
        objabi::R_TLS_LE => {
            when siz is {
                4 => {
                    out.write64((elf::R_390_TLS_LE32 as uint64) | ((elfsym as uint64) << 32))
                }
                8 => {
                    out.write64((elf::R_390_TLS_LE64 as uint64) | ((elfsym as uint64) << 32))
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_TLS_IE => {
            when siz is {
                4 => {
                    out.write64((elf::R_390_TLS_IEENT as uint64) | ((elfsym as uint64) << 32))
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            when siz is {
                4 => {
                    out.write64((elf::R_390_32 as uint64) | ((elfsym as uint64) << 32))
                }
                8 => {
                    out.write64((elf::R_390_64 as uint64) | ((elfsym as uint64) << 32))
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_GOTPCREL => {
            if siz == 4 {
                out.write64((elf::R_390_GOTENT as uint64) | ((elfsym as uint64) << 32))
            } else {
                return false
            }
        }
        objabi::R_PCREL | objabi::R_PCRELDBL | objabi::R_CALL => {
            let mutable elfrel = elf::R_390_NONE
            let r_variant = ldr.reloc_variant(s, ri)
            let mutable isdbl = r_variant & sym::RV_TYPE_MASK == sym::RV_390_DBL
            when r.type is {
                objabi::R_PCRELDBL | objabi::R_CALL => {
                    isdbl = true
                }
            }
            if ldr.sym_type(r.xsym) == sym::SDYNIMPORT and (ldr.sym_elf_type(r.xsym) == elf::STT_FUNC or r.type == objabi::R_CALL) {
                if isdbl {
                    when siz is {
                        2 => {
                            elfrel = elf::R_390_PLT16_DBL
                        }
                        4 => {
                            elfrel = elf::R_390_PLT32_DBL
                        }
                    }
                } else {
                    when siz is {
                        4 => {
                            elfrel = elf::R_390_PLT32
                        }
                        8 => {
                            elfrel = elf::R_390_PLT64
                        }
                    }
                }
            } else {
                if isdbl {
                    when siz is {
                        2 => {
                            elfrel = elf::R_390_PC16_DBL
                        }
                        4 => {
                            elfrel = elf::R_390_PC32_DBL
                        }
                    }
                } else {
                    when siz is {
                        2 => {
                            elfrel = elf::R_390_PC16
                        }
                        4 => {
                            elfrel = elf::R_390_PC32
                        }
                        8 => {
                            elfrel = elf::R_390_PC64
                        }
                    }
                }
            }
            if elfrel == elf::R_390_NONE {
                return false
            }
            out.write64((elfrel as uint64) | ((elfsym as uint64) << 32))
        }
        _ => {
            return false
        }
    }
    out.write64(r.xadd as uint64)
    return true
}

function elfsetupplt(ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable gotplt: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() == 0 {
        plt.add_uint8(0xe3)
        plt.add_uint8(0x10)
        plt.add_uint8(0xf0)
        plt.add_uint8(0x38)
        plt.add_uint8(0x00)
        plt.add_uint8(0x24)
        plt.add_uint8(0xc0)
        plt.add_uint8(0x10)
        plt.add_sym_ref(ctxt.target.arch, gotplt.sym(), 6, objabi::R_PCRELDBL, 4)
        plt.add_uint8(0xd2)
        plt.add_uint8(0x07)
        plt.add_uint8(0xf0)
        plt.add_uint8(0x30)
        plt.add_uint8(0x10)
        plt.add_uint8(0x08)
        plt.add_uint8(0xe3)
        plt.add_uint8(0x10)
        plt.add_uint8(0x10)
        plt.add_uint8(0x10)
        plt.add_uint8(0x00)
        plt.add_uint8(0x04)
        plt.add_uint8(0x07)
        plt.add_uint8(0xf1)
        plt.add_uint8(0x07)
        plt.add_uint8(0x00)
        plt.add_uint8(0x07)
        plt.add_uint8(0x00)
        plt.add_uint8(0x07)
        plt.add_uint8(0x00)
        gotplt.add_addr_plus(ctxt.target.arch, dynamic, 0)
        gotplt.add_uint64(ctxt.target.arch, 0)
        gotplt.add_uint64(ctxt.target.arch, 0)
    }
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
}

function archreloc(target: &ld::Target, ldr: &loader::Loader, syms: &ld::ArchSyms, r: loader::Reloc, s: loader::Sym, val: int64) -> (int64, integer, boolean) {
    return (val, 0, false)
}

function archrelocvariant(target: &ld::Target, mutable ldr: &loader::Loader, r: loader::Reloc, rv: sym::RelocVariant, s: loader::Sym, t: int64, p: [byte]) -> int64 {
    when rv & sym::RV_TYPE_MASK is {
        sym::RV_NONE => {
            return t
        }
        sym::RV_390_DBL => {
            if t & 1 != 0 {
                ldr.errorf(s, "%s+%v is not 2-byte aligned", ldr.sym_name(r.sym()), ldr.sym_value(r.sym()))
            }
            return t >> 1
        }
        _ => {
            ldr.errorf(s, "unexpected relocation variant %d", rv)
            return t
        }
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
        plt.add_uint8(0xc0)
        plt.add_uint8(0x10)
        plt.add_pc_rel_plus(target.arch, gotplt.sym(), gotplt.size() + 6)
        let mutable pltrelocs = plt.relocs()
        ldr.set_reloc_variant(plt.sym(), pltrelocs.count() - 1, sym::RV_390_DBL)
        gotplt.add_addr_plus(target.arch, plt.sym(), plt.size() + 8)
        plt.add_uint8(0xe3)
        plt.add_uint8(0x10)
        plt.add_uint8(0x10)
        plt.add_uint8(0x00)
        plt.add_uint8(0x00)
        plt.add_uint8(0x04)
        plt.add_uint8(0x07)
        plt.add_uint8(0xf1)
        plt.add_uint8(0x0d)
        plt.add_uint8(0x10)
        plt.add_uint8(0xe3)
        plt.add_uint8(0x10)
        plt.add_uint8(0x10)
        plt.add_uint8(0x0c)
        plt.add_uint8(0x00)
        plt.add_uint8(0x14)
        plt.add_uint8(0xc0)
        plt.add_uint8(0xf4)
        plt.add_uint32(target.arch, (-((plt.size() - 2) >> 1)) as uint32)
        plt.add_uint32(target.arch, rela.size() as uint32)
        rela.add_addr_plus(target.arch, gotplt.sym(), gotplt.size() - 8)
        let s_dynid = ldr.sym_dynid(s)
        rela.add_uint64(target.arch, elf::r_info(s_dynid as uint32, elf::R_390_JMP_SLOT as uint32))
        rela.add_uint64(target.arch, 0)
        ldr.set_plt(s, (plt.size() - 32) as int32)
    } else {
        ldr.errorf(s, "addpltsym: unsupported binary format")
    }
}

// tls_i_eto_le converts TLS Initial Exec (IE) relocation to TLS Local Exec (LE).
// On s390x, the TLS IE sequence is:
// LARL %rN, <var>@INDNTPOFF   ; 6 bytes - load address of GOT entry
// LG   %rN, 0(%rN)            ; 6 bytes - load offset from GOT
// We convert this to TLS LE by replacing it with:
// LGFI %rN, <offset>          ; 6 bytes - load 32-bit sign-extended immediate
// BCR  0,0                    ; 2 bytes - NOP
// BCR  0,0                    ; 2 bytes - NOP
// BCR  0,0                    ; 2 bytes - NOP
// The relocation offset points to byte 2 of the LARL instruction (the immediate field).
function tls_i_eto_le(mutable p: [byte], off: integer, size: integer) {
    if off < 2 {
        log::fatalf("R_390_TLS_IEENT relocation at offset %d is too small", off)
    }
    if p[off - 2] != 0xc0 or p[off - 1] & 0x0f != 0x00 {
        log::fatalf("R_390_TLS_IEENT relocation not preceded by LARL instruction: %02x %02x", p[off - 2], p[off - 1])
    }
    let reg = p[off - 1] >> 4
    p[off - 1] = (reg << 4) | 0x01
    p[off + 4] = 0x07
    p[off + 5] = 0x00
    p[off + 6] = 0x07
    p[off + 7] = 0x00
    p[off + 8] = 0x07
    p[off + 9] = 0x00
}

// Inferno utils/6l/asm.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/asm.c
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

// Translated from go1.27.5 src/cmd/link/internal/amd64/asm.go
module amd64

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import log

function gentext(ctxt: &ld::Link, ldr: &loader::Loader) {
    let (mutable initfunc, addmoduledata) = ld::prepare_addmoduledata(ctxt)
    if initfunc == nil {
        return
    }
    let o = function(op: [uint8]...) {
        for op1 in op {
            initfunc.add_uint8(op1)
        }
    }
    o(0x48, 0x8d, 0x3d)
    initfunc.add_pc_rel_plus(ctxt.target.arch, ctxt.moduledata, 0)
    o(0xe8)
    initfunc.add_sym_ref(ctxt.target.arch, addmoduledata, 0, objabi::R_CALL, 4)
    o(0xc3)
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    {
        let rt = r.type()
        when rt is {
            objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_PC32 as objabi::RelocType) => {
                if targ_type == sym::SDYNIMPORT {
                    ldr.errorf(s, "unexpected R_X86_64_PC32 relocation for dynamic symbol %s", ldr.sym_name(targ))
                }
                if targ_type == 0 or targ_type == sym::SXREF {
                    ldr.errorf(s, "unknown symbol %s in pcrel", ldr.sym_name(targ))
                }
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_PCREL)
                su.set_reloc_add(r_idx, r.reloc.add() + 4)
                return true
            }
            objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_PC64 as objabi::RelocType) => {
                if targ_type == sym::SDYNIMPORT {
                    ldr.errorf(s, "unexpected R_X86_64_PC64 relocation for dynamic symbol %s", ldr.sym_name(targ))
                }
                if targ_type == 0 or targ_type == sym::SXREF {
                    ldr.errorf(s, "unknown symbol %s in pcrel", ldr.sym_name(targ))
                }
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_PCREL)
                su.set_reloc_add(r_idx, r.reloc.add() + 8)
                return true
            }
            objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_PLT32 as objabi::RelocType) => {
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_PCREL)
                su.set_reloc_add(r_idx, r.reloc.add() + 4)
                if targ_type == sym::SDYNIMPORT {
                    addpltsym(target, ldr, syms, targ)
                    su.set_reloc_sym(r_idx, syms.plt)
                    su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
                }
                return true
            }
            objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_GOTPCREL as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_GOTPCRELX as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_REX_GOTPCRELX as objabi::RelocType) => {
                let mutable su = ldr.make_symbol_updater(s)
                if targ_type != sym::SDYNIMPORT {
                    let s_data = ldr.data(s)
                    if r.reloc.off() >= 2 and s_data[r.reloc.off() - 2] == 0x8b {
                        su.make_writable()
                        let mutable writeable_data = su.data()
                        writeable_data[r.reloc.off() - 2] = 0x8d
                        su.set_reloc_type(r_idx, objabi::R_PCREL)
                        su.set_reloc_add(r_idx, r.reloc.add() + 4)
                        return true
                    }
                }
                ld::add_got_sym(target, ldr, syms, targ, elf::R_X86_64_GLOB_DAT as uint32)
                su.set_reloc_type(r_idx, objabi::R_PCREL)
                su.set_reloc_sym(r_idx, syms.got)
                su.set_reloc_add(r_idx, r.reloc.add() + 4 + (ldr.sym_got(targ) as int64))
                return true
            }
            objabi::ELF_RELOC_OFFSET + (elf::R_X86_64_64 as objabi::RelocType) => {
                if targ_type == sym::SDYNIMPORT {
                    ldr.errorf(s, "unexpected R_X86_64_64 relocation for dynamic symbol %s", ldr.sym_name(targ))
                }
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_ADDR)
                if target.is_pie() and target.is_internal() {
                    break
                }
                return true
            }
            objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_UNSIGNED * 2 + 0 | objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_SIGNED * 2 + 0 | objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_BRANCH * 2 + 0 => {
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_ADDR)
                if target.is_pie() and target.is_internal() {
                    if rt == objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_UNSIGNED * 2 {
                        break
                    } else {
                        ldr.errorf(s, "unsupported relocation for PIE: %v", rt)
                    }
                }
                if targ_type == sym::SDYNIMPORT {
                    ldr.errorf(s, "unexpected reloc for dynamic symbol %s", ldr.sym_name(targ))
                }
                return true
            }
            objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_SUBTRACTOR * 2 + 0 => {
                let mutable su = ldr.make_symbol_updater(s)
                let (outer, off) = ld::fold_sub_symbol_offset(ldr, targ)
                if outer != s {
                    ldr.errorf(s, "unsupported X86_64_RELOC_SUBTRACTOR reloc: target %s, outer %s", ldr.sym_name(targ), ldr.sym_name(outer))
                    break
                }
                let mutable relocs = su.relocs()
                if r_idx + 1 >= relocs.count() or relocs.at(r_idx + 1).type() != objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_UNSIGNED * 2 + 0 or relocs.at(r_idx + 1).reloc.off() != r.reloc.off() {
                    ldr.errorf(s, "unexpected X86_64_RELOC_SUBTRACTOR reloc, must be followed by X86_64_RELOC_UNSIGNED at the same offset: %d %v %d", r_idx, relocs.at(r_idx + 1).type(), relocs.at(r_idx + 1).reloc.off())
                }
                su.set_reloc_type(r_idx + 1, objabi::R_PCREL)
                su.set_reloc_add(r_idx + 1, r.reloc.add() + (r.reloc.off() as int64) + (r.reloc.siz() as int64) - off)
                su.set_reloc_siz(r_idx, 0)
                return true
            }
            objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_BRANCH * 2 + 1 => {
                if targ_type == sym::SDYNIMPORT {
                    addpltsym(target, ldr, syms, targ)
                    let mutable su = ldr.make_symbol_updater(s)
                    su.set_reloc_sym(r_idx, syms.plt)
                    su.set_reloc_type(r_idx, objabi::R_PCREL)
                    su.set_reloc_add(r_idx, ldr.sym_plt(targ) as int64)
                    return true
                }
                {
                    let mutable su = ldr.make_symbol_updater(s)
                    su.set_reloc_type(r_idx, objabi::R_PCREL)
                    if targ_type == sym::SDYNIMPORT {
                        ldr.errorf(s, "unexpected pc-relative reloc for dynamic symbol %s", ldr.sym_name(targ))
                    }
                    return true
                }
            }
            objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_UNSIGNED * 2 + 1 | objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_SIGNED * 2 + 1 | objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_SIGNED_1 * 2 + 1 | objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_SIGNED_2 * 2 + 1 | objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_SIGNED_4 * 2 + 1 => {
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_PCREL)
                if targ_type == sym::SDYNIMPORT {
                    ldr.errorf(s, "unexpected pc-relative reloc for dynamic symbol %s", ldr.sym_name(targ))
                }
                return true
            }
            objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_GOT_LOAD * 2 + 1 => {
                if targ_type != sym::SDYNIMPORT {
                    let mutable sdata = ldr.data(s)
                    if r.reloc.off() < 2 or sdata[r.reloc.off() - 2] != 0x8b {
                        ldr.errorf(s, "unexpected GOT_LOAD reloc for non-dynamic symbol %s", ldr.sym_name(targ))
                        return false
                    }
                    let mutable su = ldr.make_symbol_updater(s)
                    su.make_writable()
                    sdata = su.data()
                    sdata[r.reloc.off() - 2] = 0x8d
                    su.set_reloc_type(r_idx, objabi::R_PCREL)
                    return true
                }
                {
                    if targ_type != sym::SDYNIMPORT {
                        ldr.errorf(s, "unexpected GOT reloc for non-dynamic symbol %s", ldr.sym_name(targ))
                    }
                    ld::add_got_sym(target, ldr, syms, targ, 0)
                    let mutable su = ldr.make_symbol_updater(s)
                    su.set_reloc_type(r_idx, objabi::R_PCREL)
                    su.set_reloc_sym(r_idx, syms.got)
                    su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
                    return true
                }
            }
            objabi::MACHO_RELOC_OFFSET + ld::MACHO_X86_64_RELOC_GOT * 2 + 1 => {
                if targ_type != sym::SDYNIMPORT {
                    ldr.errorf(s, "unexpected GOT reloc for non-dynamic symbol %s", ldr.sym_name(targ))
                }
                ld::add_got_sym(target, ldr, syms, targ, 0)
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_PCREL)
                su.set_reloc_sym(r_idx, syms.got)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
                return true
            }
            _ => {
                if rt >= objabi::ELF_RELOC_OFFSET {
                    ldr.errorf(s, "unexpected relocation type %d (%s)", r.type(), sym::reloc_name(target.arch, r.type()))
                    return false
                }
            }
        }
    }
    let mutable relocs = ldr.relocs(s)
    r = relocs.at(r_idx)
    when r.type() is {
        objabi::R_CALL => {
            if targ_type != sym::SDYNIMPORT {
                return true
            }
            if target.is_external() {
                return true
            }
            addpltsym(target, ldr, syms, targ)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_sym(r_idx, syms.plt)
            su.set_reloc_add(r_idx, ldr.sym_plt(targ) as int64)
            return true
        }
        objabi::R_PCREL => {
            if targ_type == sym::SDYNIMPORT and ldr.sym_type(s).is_text() and target.is_darwin() {
                if r.reloc.add() != 0 {
                    ldr.errorf(s, "unexpected nonzero addend for dynamic symbol %s", ldr.sym_name(targ))
                    return false
                }
                let mutable su = ldr.make_symbol_updater(s)
                if r.reloc.off() >= 2 and su.data()[r.reloc.off() - 2] == 0x8d {
                    su.make_writable()
                    su.data()[r.reloc.off() - 2] = 0x8b
                    if target.is_internal() {
                        ld::add_got_sym(target, ldr, syms, targ, 0)
                        su.set_reloc_sym(r_idx, syms.got)
                        su.set_reloc_add(r_idx, ldr.sym_got(targ) as int64)
                    } else {
                        su.set_reloc_type(r_idx, objabi::R_GOTPCREL)
                    }
                    return true
                }
                ldr.errorf(s, "unexpected R_PCREL reloc for dynamic symbol %s: not preceded by LEAQ instruction", ldr.sym_name(targ))
            }
        }
        objabi::R_ADDR => {
            if ldr.sym_type(s).is_text() and target.is_elf_inner() {
                let mutable su = ldr.make_symbol_updater(s)
                if target.is_solaris() {
                    addpltsym(target, ldr, syms, targ)
                    su.set_reloc_sym(r_idx, syms.plt)
                    su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_plt(targ) as int64))
                    return true
                }
                ld::add_got_sym(target, ldr, syms, targ, elf::R_X86_64_GLOB_DAT as uint32)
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
                    rela.add_uint64(target.arch, elf::r_info(0, elf::R_X86_64_RELATIVE as uint32))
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
        objabi::R_GOTPCREL => {
            if target.is_external() {
                return true
            }
        }
    }
    return false
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, sectoff: int64) -> boolean {
    out.write64(sectoff as uint64)
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    let siz = r.size
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            if siz == 4 {
                out.write64((elf::R_X86_64_32 as uint64) | ((elfsym as uint64) << 32))
            } else if siz == 8 {
                out.write64((elf::R_X86_64_64 as uint64) | ((elfsym as uint64) << 32))
            } else {
                return false
            }
        }
        objabi::R_TLS_LE => {
            if siz == 4 {
                out.write64((elf::R_X86_64_TPOFF32 as uint64) | ((elfsym as uint64) << 32))
            } else {
                return false
            }
        }
        objabi::R_TLS_IE => {
            if siz == 4 {
                out.write64((elf::R_X86_64_GOTTPOFF as uint64) | ((elfsym as uint64) << 32))
            } else {
                return false
            }
        }
        objabi::R_CALL => {
            if siz == 4 {
                if ldr.sym_type(r.xsym) == sym::SDYNIMPORT {
                    out.write64((elf::R_X86_64_PLT32 as uint64) | ((elfsym as uint64) << 32))
                } else {
                    out.write64((elf::R_X86_64_PC32 as uint64) | ((elfsym as uint64) << 32))
                }
            } else {
                return false
            }
        }
        objabi::R_PCREL => {
            if siz == 4 {
                if ldr.sym_type(r.xsym) == sym::SDYNIMPORT and ldr.sym_elf_type(r.xsym) == elf::STT_FUNC {
                    out.write64((elf::R_X86_64_PLT32 as uint64) | ((elfsym as uint64) << 32))
                } else {
                    out.write64((elf::R_X86_64_PC32 as uint64) | ((elfsym as uint64) << 32))
                }
            } else {
                return false
            }
        }
        objabi::R_GOTPCREL => {
            if siz == 4 {
                out.write64((elf::R_X86_64_GOTPCREL as uint64) | ((elfsym as uint64) << 32))
            } else {
                return false
            }
        }
        _ => {
            return false
        }
    }
    out.write64(r.xadd as uint64)
    return true
}

function machoreloc1(arch: &sys::Arch, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, sectoff: int64) -> boolean {
    let mutable v: uint32 = 0
    let rs = r.xsym
    let rt = r.type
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
            v |= ld::MACHO_X86_64_RELOC_UNSIGNED << 28
        }
        objabi::R_CALL => {
            v |= 1 << 24
            v |= ld::MACHO_X86_64_RELOC_BRANCH << 28
        }
        objabi::R_PCREL => {
            v |= 1 << 24
            v |= ld::MACHO_X86_64_RELOC_SIGNED << 28
        }
        objabi::R_GOTPCREL => {
            v |= 1 << 24
            v |= ld::MACHO_X86_64_RELOC_GOT_LOAD << 28
        }
        _ => {
            return false
        }
    }
    when r.size is {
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
    let mutable v: uint32 = 0
    let rs = r.xsym
    let rt = r.type
    if ldr.sym_dynid(rs) < 0 {
        ldr.errorf(s, "reloc %d (%s) to non-coff symbol %s type=%d (%s)", rt, sym::reloc_name(arch, rt), ldr.sym_name(rs), ldr.sym_type(rs), ldr.sym_type(rs))
        return false
    }
    out.write32(sectoff as uint32)
    out.write32(ldr.sym_dynid(rs) as uint32)
    when rt is {
        objabi::R_DWARFSECREF => {
            v = ld::IMAGE_REL_AMD64_SECREL
        }
        objabi::R_ADDR => {
            if r.size == 8 {
                v = ld::IMAGE_REL_AMD64_ADDR64
            } else {
                v = ld::IMAGE_REL_AMD64_ADDR32
            }
        }
        objabi::R_PEIMAGEOFF => {
            v = ld::IMAGE_REL_AMD64_ADDR32_NB
        }
        objabi::R_CALL | objabi::R_PCREL => {
            v = ld::IMAGE_REL_AMD64_REL32
        }
        _ => {
            return false
        }
    }
    out.write16(v as uint16)
    return true
}

function archreloc(_: &ld::Target, _: &loader::Loader, _: &ld::ArchSyms, _: loader::Reloc, _: loader::Sym, _: int64) -> (int64, integer, boolean) {
    return (-1, 0, false)
}

function archrelocvariant(_: &ld::Target, _: &loader::Loader, _: loader::Reloc, _: sym::RelocVariant, _: loader::Sym, _: int64, _: [byte]) -> int64 {
    log::fatalf("unexpected relocation variant")
    return -1
}

function elfsetupplt(ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, mutable got: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() == 0 {
        plt.add_uint8(0xff)
        plt.add_uint8(0x35)
        plt.add_pc_rel_plus(ctxt.target.arch, got.sym(), 8)
        plt.add_uint8(0xff)
        plt.add_uint8(0x25)
        plt.add_pc_rel_plus(ctxt.target.arch, got.sym(), 16)
        plt.add_uint32(ctxt.target.arch, 0x00401f0f)
        got.add_addr_plus(ctxt.target.arch, dynamic, 0)
        got.add_uint64(ctxt.target.arch, 0)
        got.add_uint64(ctxt.target.arch, 0)
    }
}

function addpltsym(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    ld::adddynsym(ldr, target, syms, s)
    if target.is_elf_inner() {
        let mutable plt = ldr.make_symbol_updater(syms.plt)
        let mutable got = ldr.make_symbol_updater(syms.gotplt)
        let mutable rela = ldr.make_symbol_updater(syms.rela_plt)
        if plt.size() == 0 {
            panic("plt is not set up")
        }
        plt.add_uint8(0xff)
        plt.add_uint8(0x25)
        plt.add_pc_rel_plus(target.arch, got.sym(), got.size())
        got.add_addr_plus(target.arch, plt.sym(), plt.size())
        plt.add_uint8(0x68)
        plt.add_uint32(target.arch, ((got.size() - 24 - 8) / 8) as uint32)
        plt.add_uint8(0xe9)
        plt.add_uint32(target.arch, (-(plt.size() + 4)) as uint32)
        rela.add_addr_plus(target.arch, got.sym(), got.size() - 8)
        let s_dynid = ldr.sym_dynid(s)
        rela.add_uint64(target.arch, elf::r_info(s_dynid as uint32, elf::R_X86_64_JMP_SLOT as uint32))
        rela.add_uint64(target.arch, 0)
        ldr.set_plt(s, (plt.size() - 16) as int32)
    } else if target.is_darwin() {
        ld::add_got_sym(target, ldr, syms, s, 0)
        let s_dynid = ldr.sym_dynid(s)
        let mutable lep = ldr.make_symbol_updater(syms.link_edit_plt)
        lep.add_uint32(target.arch, s_dynid as uint32)
        let mutable plt = ldr.make_symbol_updater(syms.plt)
        ldr.set_plt(s, plt.size() as int32)
        plt.add_uint8(0xff)
        plt.add_uint8(0x25)
        plt.add_pc_rel_plus(target.arch, syms.got, ldr.sym_got(s) as int64)
    } else {
        ldr.errorf(s, "addpltsym: unsupported binary format")
    }
}

function tls_i_eto_le(p: [byte], off: integer, size: integer) {
    if off < 3 {
        log::fatal("R_X86_64_GOTTPOFF reloc not preceded by MOVQ or ADDQ instruction")
    }
    let mutable op = p[off - 3..<off]
    let reg = op[2] >> 3
    if op[1] == 0x8b or reg == 4 {
        if op[0] == 0x4c {
            op[0] = 0x49
        } else if size == 4 and op[0] == 0x44 {
            op[0] = 0x41
        }
        if op[1] == 0x8b {
            op[1] = 0xc7
        } else {
            op[1] = 0x81
        }
        op[2] = 0xc0 | reg
    } else {
        log::fatalf("expected TLS IE op to be MOVQ, got %v", op)
    }
}

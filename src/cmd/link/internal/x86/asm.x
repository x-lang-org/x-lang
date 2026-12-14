// Inferno utils/8l/asm.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/8l/asm.c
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

// Translated from go1.27.5 src/cmd/link/internal/x86/asm.go
module x86

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import log

function gentext(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    if ctxt.dynlinking_go() {
    } else {
        when ctxt.target.build_mode is {
            ld::BUILD_MODE_C_ARCHIVE => {
                if not ctxt.target.is_elf {
                    return
                }
            }
            ld::BUILD_MODE_PIE | ld::BUILD_MODE_C_SHARED | ld::BUILD_MODE_PLUGIN => {
            }
            _ => {
                return
            }
        }
    }
    let mutable thunks = ([loader::Sym])::with_capacity(7 + ctxt.textp.length())
    for r in [
        struct { name: string, num: byte } { name: "ax", num: 0 },
        struct { name: string, num: byte } { name: "cx", num: 1 },
        struct { name: string, num: byte } { name: "dx", num: 2 },
        struct { name: string, num: byte } { name: "bx", num: 3 },
        struct { name: string, num: byte } { name: "bp", num: 5 },
        struct { name: string, num: byte } { name: "si", num: 6 },
        struct { name: string, num: byte } { name: "di", num: 7 }
    ] {
        let mutable thunkfunc = ldr.create_sym_for_update("__x86.get_pc_thunk." + r.name, 0)
        {
            let t = thunkfunc.type()
            if t != 0 and t != sym::SXREF and t != sym::SDYNIMPORT and t != sym::SUNDEFEXT {
                continue
            }
        }
        thunkfunc.set_type(sym::STEXT)
        ldr.set_attr_local(thunkfunc.sym(), true)
        let o = function(op: [uint8]...) {
            for op1 in op {
                thunkfunc.add_uint8(op1)
            }
        }
        o(0x8b, 0x04 + (r.num << 3), 0x24)
        o(0xc3)
        thunks = thunks.appending(thunkfunc.sym())
    }
    ctxt.textp = thunks.extend(ctxt.textp)
    let (mutable initfunc, addmoduledata) = ld::prepare_addmoduledata(ctxt)
    if initfunc == nil {
        return
    }
    let o = function(op: [uint8]...) {
        for op1 in op {
            initfunc.add_uint8(op1)
        }
    }
    o(0x53)
    o(0xe8)
    initfunc.add_sym_ref(ctxt.target.arch, ldr.lookup("__x86.get_pc_thunk.cx", 0), 0, objabi::R_CALL, 4)
    o(0x8d, 0x81)
    initfunc.add_pc_rel_plus(ctxt.target.arch, ctxt.moduledata, 6)
    o(0x8d, 0x99)
    let gotsym = ldr.lookup_or_create_sym("_GLOBAL_OFFSET_TABLE_", 0)
    initfunc.add_sym_ref(ctxt.target.arch, gotsym, 12, objabi::R_PCREL, 4)
    o(0xe8)
    initfunc.add_sym_ref(ctxt.target.arch, addmoduledata, 0, objabi::R_CALL, 4)
    o(0x5b)
    o(0xc3)
}

function adddynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_386_PC32 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_386_PC32 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            if targ_type == 0 or targ_type == sym::SXREF {
                ldr.errorf(s, "unknown symbol %s in pcrel", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + 4)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_386_PLT32 as objabi::RelocType) => {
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
        objabi::ELF_RELOC_OFFSET + (elf::R_386_GOT32 as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_386_GOT32_X as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            if targ_type != sym::SDYNIMPORT {
                let s_data = ldr.data(s)
                if r.reloc.off() >= 2 and s_data[r.reloc.off() - 2] == 0x8b {
                    su.make_writable()
                    let mutable writeable_data = su.data()
                    writeable_data[r.reloc.off() - 2] = 0x8d
                    su.set_reloc_type(r_idx, objabi::R_GOTOFF)
                    return true
                }
                if r.reloc.off() >= 2 and s_data[r.reloc.off() - 2] == 0xff and s_data[r.reloc.off() - 1] == 0xb3 {
                    su.make_writable()
                    let mutable writeable_data = su.data()
                    writeable_data[r.reloc.off() - 2] = 0x36
                    writeable_data[r.reloc.off() - 1] = 0x68
                    su.set_reloc_type(r_idx, objabi::R_ADDR)
                    return true
                }
                ldr.errorf(s, "unexpected GOT reloc for non-dynamic symbol %s", ldr.sym_name(targ))
                return false
            }
            ld::add_got_sym(target, ldr, syms, targ, elf::R_386_GLOB_DAT as uint32)
            su.set_reloc_type(r_idx, objabi::R_CONST)
            su.set_reloc_sym(r_idx, 0)
            su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_386_GOTOFF as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_GOTOFF)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_386_GOTPC as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_sym(r_idx, syms.got)
            su.set_reloc_add(r_idx, r.reloc.add() + 4)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_386_32 as objabi::RelocType) => {
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_386_32 relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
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
        objabi::R_CALL | objabi::R_PCREL => {
            if target.is_external() {
                return true
            }
            addpltsym(target, ldr, syms, targ)
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_sym(r_idx, syms.plt)
            su.set_reloc_add(r_idx, ldr.sym_plt(targ) as int64)
            return true
        }
        objabi::R_ADDR => {
            if not ldr.sym_type(s).is_data() {
                break
            }
            if target.is_elf() {
                ld::adddynsym(ldr, target, syms, targ)
                let mutable rel = ldr.make_symbol_updater(syms.rel)
                rel.add_addr_plus(target.arch, s, r.reloc.off() as int64)
                rel.add_uint32(target.arch, elf::r_info32(ldr.sym_dynid(targ) as uint32, elf::R_386_32 as uint32))
                let mutable su = ldr.make_symbol_updater(s)
                su.set_reloc_type(r_idx, objabi::R_CONST)
                su.set_reloc_sym(r_idx, 0)
                return true
            }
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
                out.write32((elf::R_386_32 as uint32) | ((elfsym as uint32) << 8))
            } else {
                return false
            }
        }
        objabi::R_GOTPCREL => {
            if siz == 4 {
                out.write32(elf::R_386_GOTPC as uint32)
                if ldr.sym_name(r.xsym) != "_GLOBAL_OFFSET_TABLE_" {
                    out.write32(sectoff as uint32)
                    out.write32((elf::R_386_GOT32 as uint32) | ((elfsym as uint32) << 8))
                }
            } else {
                return false
            }
        }
        objabi::R_CALL => {
            if siz == 4 {
                if ldr.sym_type(r.xsym) == sym::SDYNIMPORT {
                    out.write32((elf::R_386_PLT32 as uint32) | ((elfsym as uint32) << 8))
                } else {
                    out.write32((elf::R_386_PC32 as uint32) | ((elfsym as uint32) << 8))
                }
            } else {
                return false
            }
        }
        objabi::R_PCREL => {
            if siz == 4 {
                out.write32((elf::R_386_PC32 as uint32) | ((elfsym as uint32) << 8))
            } else {
                return false
            }
        }
        objabi::R_TLS_LE => {
            if siz == 4 {
                out.write32((elf::R_386_TLS_LE as uint32) | ((elfsym as uint32) << 8))
            } else {
                return false
            }
        }
        objabi::R_TLS_IE => {
            if siz == 4 {
                out.write32(elf::R_386_GOTPC as uint32)
                out.write32(sectoff as uint32)
                out.write32((elf::R_386_TLS_GOTIE as uint32) | ((elfsym as uint32) << 8))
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

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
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
            v = ld::IMAGE_REL_I386_SECREL
        }
        objabi::R_ADDR => {
            v = ld::IMAGE_REL_I386_DIR32
        }
        objabi::R_PEIMAGEOFF => {
            v = ld::IMAGE_REL_I386_DIR32_NB
        }
        objabi::R_CALL | objabi::R_PCREL => {
            v = ld::IMAGE_REL_I386_REL32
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
        plt.add_addr_plus(ctxt.target.arch, got.sym(), 4)
        plt.add_uint8(0xff)
        plt.add_uint8(0x25)
        plt.add_addr_plus(ctxt.target.arch, got.sym(), 8)
        plt.add_uint32(ctxt.target.arch, 0)
        got.add_addr_plus(ctxt.target.arch, dynamic, 0)
        got.add_uint32(ctxt.target.arch, 0)
        got.add_uint32(ctxt.target.arch, 0)
    }
}

function addpltsym(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    ld::adddynsym(ldr, target, syms, s)
    if target.is_elf() {
        let mutable plt = ldr.make_symbol_updater(syms.plt)
        let mutable got = ldr.make_symbol_updater(syms.gotplt)
        let mutable rel = ldr.make_symbol_updater(syms.rel_plt)
        if plt.size() == 0 {
            panic("plt is not set up")
        }
        plt.add_uint8(0xff)
        plt.add_uint8(0x25)
        plt.add_addr_plus(target.arch, got.sym(), got.size())
        got.add_addr_plus(target.arch, plt.sym(), plt.size())
        plt.add_uint8(0x68)
        plt.add_uint32(target.arch, rel.size() as uint32)
        plt.add_uint8(0xe9)
        plt.add_uint32(target.arch, (-(plt.size() + 4)) as uint32)
        rel.add_addr_plus(target.arch, got.sym(), got.size() - 4)
        let s_dynid = ldr.sym_dynid(s)
        rel.add_uint32(target.arch, elf::r_info32(s_dynid as uint32, elf::R_386_JMP_SLOT as uint32))
        ldr.set_plt(s, (plt.size() - 16) as int32)
    } else {
        ldr.errorf(s, "addpltsym: unsupported binary format")
    }
}

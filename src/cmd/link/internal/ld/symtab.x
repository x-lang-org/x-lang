// Inferno utils/6l/span.c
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

// Translated from go1.27.5 src/cmd/link/internal/ld/symtab.go
module ld

import cmd.internal.obj
import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import fmt
import internal.buildcfg
import path.filepath
import strings

function putelfstr(s: string) -> integer {
    if elfstrdat.length() == 0 and s != "" {
        putelfstr("")
    }
    let off = elfstrdat.length()
    elfstrdat = elfstrdat.extend(s)
    elfstrdat = elfstrdat.appending(0)
    return off
}

function putelfsyment(mutable out: &OutBuf, off: integer, addr: int64, size: int64, info: uint8, shndx: elf::SectionIndex, other: integer) {
    if elf64 {
        out.write32(off as uint32)
        out.write8(info)
        out.write8(other as uint8)
        out.write16(shndx as uint16)
        out.write64(addr as uint64)
        out.write64(size as uint64)
        sym_size += ELF64_SYMSIZE
    } else {
        out.write32(off as uint32)
        out.write32(addr as uint32)
        out.write32(size as uint32)
        out.write8(info)
        out.write8(other as uint8)
        out.write16(shndx as uint16)
        sym_size += ELF32_SYMSIZE
    }
}

function putelfsym(mutable ctxt: &Link, x: loader::Sym, typ: elf::SymType, curbind: elf::SymBind) {
    let mutable ldr = ctxt.loader
    let mutable addr = ldr.sym_value(x)
    let mutable size = ldr.sym_size(x)
    let mutable xo = x
    if ldr.outer_sym(x) != 0 {
        xo = ldr.outer_sym(x)
    }
    let xot = ldr.sym_type(xo)
    let xosect = ldr.sym_sect(xo)
    let mutable elfshnum: elf::SectionIndex = 0
    if xot == sym::SDYNIMPORT or xot == sym::SHOSTOBJ or xot == sym::SUNDEFEXT {
        elfshnum = elf::SHN_UNDEF
        size = 0
    } else {
        if xosect == nil {
            ldr.errorf(x, "missing section in putelfsym")
            return
        }
        if xosect.elfsect == nil {
            ldr.errorf(x, "missing ELF section in putelfsym")
            return
        }
        elfshnum = elf_shdr_shnum(assert_as<&ElfShdr>(xosect.elfsect))
    }
    let mutable sname = ldr.sym_extname(x)
    sname = mangle_abi_name(ctxt, ldr, x, sname)
    let mutable bind = elf::STB_GLOBAL
    if (ldr.is_file_local(x) and not is_static_tmp(sname)) or ldr.attr_visibility_hidden(x) or ldr.attr_local(x) or (ldr.is_content_hashed(x) and ldr.sym_type(x).is_text()) {
        bind = elf::STB_LOCAL
    }
    if not ctxt.dynlinking_go() and ctxt.target.is_external() and not ldr.attr_cgo_export_static(x) and elfshnum != elf::SHN_UNDEF {
        bind = elf::STB_LOCAL
    }
    if ctxt.target.link_mode == LINK_EXTERNAL and elfshnum != elf::SHN_UNDEF {
        addr -= xosect.vaddr as int64
    }
    let mutable other = elf::STV_DEFAULT as integer
    if ldr.attr_visibility_hidden(x) {
        other = elf::STV_HIDDEN as integer
    }
    if ctxt.target.is_ppc64() and typ == elf::STT_FUNC and ldr.attr_shared(x) {
        let has_p_crel = buildcfg::goppc64 >= 10 and buildcfg::goos == "linux"
        if not has_p_crel and ldr.sym_name(x) != "runtime.duffzero" and ldr.sym_name(x) != "runtime.duffcopy" {
            other |= 3 << 5
        }
    }
    if not ctxt.dynlinking_go() {
        sname = strings::replace_all(sname, "·", ".")
    }
    if ctxt.dynlinking_go() and bind == elf::STB_GLOBAL and curbind == elf::STB_LOCAL and ldr.sym_type(x).is_text() {
        putelfsyment(ctxt.out, putelfstr("local." + sname), addr, size, elf::st_info(elf::STB_LOCAL, typ), elfshnum, other)
        ldr.set_sym_local_elf_sym(x, ctxt.numelfsym as int32)
        ctxt.numelfsym += 1
        return
    } else if bind != curbind {
        return
    }
    putelfsyment(ctxt.out, putelfstr(sname), addr, size, elf::st_info(bind, typ), elfshnum, other)
    ldr.set_sym_elf_sym(x, ctxt.numelfsym as int32)
    ctxt.numelfsym += 1
}

function putelfsectionsym(mutable ctxt: &Link, out: &OutBuf, s: loader::Sym, shndx: elf::SectionIndex) {
    putelfsyment(out, 0, 0, 0, elf::st_info(elf::STB_LOCAL, elf::STT_SECTION), shndx, 0)
    ctxt.loader.set_sym_elf_sym(s, ctxt.numelfsym as int32)
    ctxt.numelfsym += 1
}

function genelfsym(mutable ctxt: &Link, elfbind: elf::SymBind) {
    let mutable ldr = ctxt.loader
    let mutable s = ldr.lookup("runtime.text", 0)
    putelfsym(ctxt, s, elf::STT_FUNC, elfbind)
    for (k, sect) in segtext.sections[1..] {
        let n = k + 1
        if sect.name != ".text" or (ctxt.target.is_aix() and ctxt.target.is_external()) {
            break
        }
        s = ldr.lookup(fmt::sprintf("runtime.text.%d", n), 0)
        if s == 0 {
            break
        }
        if not ldr.sym_type(s).is_text() {
            panic("unexpected type for runtime.text symbol")
        }
        putelfsym(ctxt, s, elf::STT_FUNC, elfbind)
    }
    for s in ctxt.textp {
        putelfsym(ctxt, s, elf::STT_FUNC, elfbind)
    }
    s = ldr.lookup("runtime.etext", 0)
    if ldr.sym_type(s).is_text() {
        putelfsym(ctxt, s, elf::STT_FUNC, elfbind)
    }
    let should_be_in_symbol_table = function(s: loader::Sym) -> boolean {
        if ldr.attr_not_in_symbol_table(s) {
            return false
        }
        let sn = ldr.sym_name(s)
        if (sn == "" or sn[0] == '.') and ldr.is_file_local(s) {
            panic(fmt::sprintf("unexpected file local symbol %d %s<%d>\n", s, sn, ldr.sym_version(s)))
        }
        if (sn == "" or sn[0] == '.') and not ldr.is_file_local(s) {
            return false
        }
        return true
    }
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) {
                s += 1
                continue
            }
            let st = ldr.sym_type(s)
            if st >= sym::SELFRXSECT and st < sym::S_FIRST_UNALLOCATED {
                let mutable typ = elf::STT_OBJECT
                if st == sym::STLSBSS {
                    if ctxt.target.is_internal() {
                        s += 1
                        continue
                    }
                    typ = elf::STT_TLS
                }
                if not should_be_in_symbol_table(s) {
                    s += 1
                    continue
                }
                putelfsym(ctxt, s, typ, elfbind)
                s += 1
                continue
            }
            if st == sym::SHOSTOBJ or st == sym::SDYNIMPORT or st == sym::SUNDEFEXT {
                putelfsym(ctxt, s, ldr.sym_elf_type(s), elfbind)
            }
            s += 1
        }
    }
}

function asm_elf_sym(mutable ctxt: &Link) {
    putelfsyment(ctxt.out, 0, 0, 0, elf::st_info(elf::STB_LOCAL, elf::STT_NOTYPE), 0, 0)
    dwarfaddelfsectionsyms(ctxt)
    putelfsyment(ctxt.out, putelfstr("go.go"), 0, 0, elf::st_info(elf::STB_LOCAL, elf::STT_FILE), elf::SHN_ABS, 0)
    ctxt.numelfsym += 1
    let bindings: [elf::SymBind] = [elf::STB_LOCAL, elf::STB_GLOBAL]
    for elfbind in bindings {
        if elfbind == elf::STB_GLOBAL {
            elfglobalsymndx = ctxt.numelfsym
        }
        genelfsym(ctxt, elfbind)
    }
}

function putplan9sym(mutable ctxt: &Link, mutable ldr: &loader::Loader, s: loader::Sym, char: SymbolType) {
    let mutable t = char as integer
    if ldr.is_file_local(s) {
        t += 'a' - 'A'
    }
    let mutable l = 4
    let addr = ldr.sym_value(s)
    if ctxt.target.is_amd64() and not flag8 {
        ctxt.out.write32b((addr >> 32) as uint32)
        l = 8
    }
    ctxt.out.write32b(addr as uint32)
    ctxt.out.write8((t + 0x80) as uint8)
    let mutable name = ldr.sym_name(s)
    name = mangle_abi_name(ctxt, ldr, s, name)
    ctxt.out.write_string(name)
    ctxt.out.write8(0)
    sym_size += (l as int32) + 1 + (name.length() as int32) + 1
}

function asmb_plan9_sym(ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let mutable s = ldr.lookup("runtime.text", 0)
    if ldr.sym_type(s).is_text() {
        putplan9sym(ctxt, ldr, s, TEXT_SYM)
    }
    s = ldr.lookup("runtime.etext", 0)
    if ldr.sym_type(s).is_text() {
        putplan9sym(ctxt, ldr, s, TEXT_SYM)
    }
    for s in ctxt.textp {
        putplan9sym(ctxt, ldr, s, TEXT_SYM)
    }
    let should_be_in_symbol_table = function(s: loader::Sym) -> boolean {
        if ldr.attr_not_in_symbol_table(s) {
            return false
        }
        let name = ldr.sym_name(s)
        if name == "" or name[0] == '.' {
            return false
        }
        return true
    }
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) {
                s += 1
                continue
            }
            let t = ldr.sym_type(s)
            if t >= sym::SELFRXSECT and t < sym::S_FIRST_UNALLOCATED {
                if t == sym::STLSBSS {
                    s += 1
                    continue
                }
                if not should_be_in_symbol_table(s) {
                    s += 1
                    continue
                }
                let mutable char = DATA_SYM
                if t == sym::SBSS or t == sym::SNOPTRBSS {
                    char = BSS_SYM
                }
                putplan9sym(ctxt, ldr, s, char)
            }
            s += 1
        }
    }
}

// Create a table with information on the text sections.
// Return the symbol of the table, and number of sections.
function textsectionmap(mutable ctxt: &Link) -> (loader::Sym, uint32) {
    let mutable ldr = ctxt.loader
    let mutable t = ldr.create_sym_for_update("runtime.textsectionmap", 0)
    t.set_type(sym::SRODATA)
    let mutable nsections = 0 as int64
    for sect in segtext.sections {
        if sect.name == ".text" {
            nsections += 1
        } else {
            break
        }
    }
    t.ext_sym_payload.grow(3 * nsections * (ctxt.target.arch.ptr_size as int64))
    let mutable off = 0 as int64
    let mutable n = 0
    let textbase = segtext.sections[0].vaddr
    for sect in segtext.sections {
        if sect.name != ".text" {
            break
        }
        let vaddr = sect.vaddr - textbase
        off = t.set_uint(ctxt.target.arch, off, vaddr)
        let end = vaddr + sect.length
        off = t.set_uint(ctxt.target.arch, off, end)
        let mutable name = "runtime.text"
        if n != 0 {
            name = fmt::sprintf("runtime.text.%d", n)
        }
        let s = ldr.lookup(name, 0)
        if s == 0 {
            ctxt.errorf(s, "Unable to find symbol %s\n", name)
        }
        off = t.set_addr(ctxt.target.arch, off, s)
        n += 1
    }
    return (t.sym(), n as uint32)
}

function (mutable ctxt: &Link).symtab(pcln: &Pclntab) -> [sym::SymKind] {
    let mutable ldr = ctxt.loader
    if not ctxt.target.is_aix() and not ctxt.target.is_wasm() {
        when ctxt.target.build_mode is {
            BUILD_MODE_C_ARCHIVE | BUILD_MODE_C_SHARED => {
                let s = ldr.lookup(*flag_entry_symbol, sym::SYM_VER_ABI0)
                if s != 0 {
                    addinitarrdata(ctxt, ldr, s)
                }
            }
        }
    }
    ctxt.xdefine("runtime.rodata", sym::SRODATA, 0)
    ctxt.xdefine("runtime.erodata", sym::SRODATAEND, 0)
    ctxt.xdefine("runtime.types", sym::SRODATA, 0)
    ctxt.xdefine("runtime.etypes", sym::SRODATA, 0)
    ctxt.xdefine("runtime.noptrdata", sym::SNOPTRDATA, 0)
    ctxt.xdefine("runtime.enoptrdata", sym::SNOPTRDATAEND, 0)
    ctxt.xdefine("runtime.data", sym::SDATA, 0)
    ctxt.xdefine("runtime.edata", sym::SDATAEND, 0)
    ctxt.xdefine("runtime.bss", sym::SBSS, 0)
    ctxt.xdefine("runtime.ebss", sym::SBSS, 0)
    ctxt.xdefine("runtime.noptrbss", sym::SNOPTRBSS, 0)
    ctxt.xdefine("runtime.enoptrbss", sym::SNOPTRBSS, 0)
    ctxt.xdefine("runtime.gcmask.*", sym::SNOPTRBSS, 0)
    ctxt.xdefine("runtime.covctrs", sym::SNOPTRBSS, 0)
    ctxt.xdefine("runtime.ecovctrs", sym::SNOPTRBSS, 0)
    ctxt.xdefine("runtime.end", sym::SBSS, 0)
    ctxt.xdefine("runtime.epclntab", sym::SRODATA, 0)
    let mutable s = ldr.create_sym_for_update("runtime.gcdata", 0)
    s.set_type(sym::SRODATA)
    s.set_size(0)
    ctxt.xdefine("runtime.egcdata", sym::SRODATA, 0)
    s = ldr.create_sym_for_update("runtime.gcbss", 0)
    s.set_type(sym::SRODATA)
    s.set_size(0)
    ctxt.xdefine("runtime.egcbss", sym::SRODATA, 0)
    s = ldr.create_sym_for_update("type:*", 0)
    s.set_type(sym::STYPE)
    s.set_size(0)
    s.set_align(ctxt.target.arch.ptr_size as int32)
    let symtype = s.sym()
    set_carrier_sym(sym::STYPE, symtype)
    let group_sym = function(name: string, t: sym::SymKind) -> loader::Sym {
        let mutable s = ldr.create_sym_for_update(name, 0)
        s.set_type(t)
        s.set_size(0)
        s.set_align(ctxt.target.arch.ptr_size as int32)
        s.set_local(true)
        set_carrier_sym(t, s.sym())
        return s.sym()
    }
    let symgostring = group_sym("go:string.*", sym::SGOSTRING)
    let symgofunc = group_sym("go:funcdesc", sym::SGOFUNC)
    let symgcbits = group_sym("runtime.gcbits.*", sym::SGCBITS)
    let symgcmask = group_sym("runtime.gcmask.*", sym::SGCMASK)
    let nsym = ldr.n_sym() as loader::Sym
    let mutable sym_group_type = ([sym::SymKind])::with_length(nsym)
    {
        let mutable s = 1 as loader::Sym
        while s < nsym {
            if (not ctxt.target.is_external() and ldr.is_file_local(s) and not ldr.is_from_assembly(s) and ldr.sym_pkg(s) != "") or (ctxt.target.link_mode == LINK_INTERNAL and ldr.sym_type(s) == sym::SCOVERAGE_COUNTER) {
                ldr.set_attr_not_in_symbol_table(s, true)
            }
            if not ldr.attr_reachable(s) or ldr.attr_special(s) {
                s += 1
                continue
            }
            if ldr.sym_type(s) == sym::SNOPTRBSS and strings::has_prefix(ldr.sym_name(s), "type:.gcmask.") {
                sym_group_type[s] = sym::SGCMASK
                ldr.set_attr_not_in_symbol_table(s, true)
                ldr.set_carrier_sym(s, symgcmask)
                s += 1
                continue
            }
            if ldr.sym_type(s) != sym::SRODATA and ldr.sym_type(s) != sym::SGOFUNC {
                s += 1
                continue
            }
            let name = ldr.sym_name(s)
            when {
                strings::has_prefix(name, "go:string.") => {
                    sym_group_type[s] = sym::SGOSTRING
                    ldr.set_attr_not_in_symbol_table(s, true)
                    ldr.set_carrier_sym(s, symgostring)
                }
                strings::has_prefix(name, "runtime.gcbits.") => {
                    sym_group_type[s] = sym::SGCBITS
                    ldr.set_attr_not_in_symbol_table(s, true)
                    ldr.set_carrier_sym(s, symgcbits)
                }
                strings::has_suffix(name, "·f") => {
                    if not ctxt.dynlinking_go() {
                        ldr.set_attr_not_in_symbol_table(s, true)
                        ldr.set_carrier_sym(s, symgofunc)
                    }
                    sym_group_type[s] = sym::SGOFUNC
                }
                strings::has_prefix(name, "type:") => {
                    if not ctxt.dynlinking_go() {
                        ldr.set_attr_not_in_symbol_table(s, true)
                        ldr.set_carrier_sym(s, symtype)
                    }
                    sym_group_type[s] = sym::STYPE
                }
                ldr.is_itab(s) => {
                    if not ctxt.dynlinking_go() {
                        ldr.set_attr_not_in_symbol_table(s, true)
                        ldr.set_carrier_sym(s, symtype)
                    }
                    sym_group_type[s] = sym::STYPE
                }
            }
            s += 1
        }
    }
    if ctxt.target.build_mode == BUILD_MODE_SHARED {
        let mutable abihashgostr = ldr.create_sym_for_update("go:link.abihash." + filepath::base(*flag_outfile), 0)
        abihashgostr.set_type(sym::SRODATA)
        let hashsym = ldr.lookup_or_create_sym("go:link.abihashbytes", 0)
        abihashgostr.add_addr(ctxt.target.arch, hashsym)
        abihashgostr.add_uint(ctxt.target.arch, ldr.sym_size(hashsym) as uint64)
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN or ctxt.can_use_plugins() {
        for l in ctxt.library {
            let mutable s = ldr.create_sym_for_update("go:link.pkghashbytes." + l.pkg, 0)
            s.set_type(sym::SRODATA)
            s.set_size(l.fingerprint.length() as int64)
            s.set_data(l.fingerprint[..])
            let mutable str = ldr.create_sym_for_update("go:link.pkghash." + l.pkg, 0)
            str.set_type(sym::SRODATA)
            str.add_addr(ctxt.target.arch, s.sym())
            str.add_uint(ctxt.target.arch, l.fingerprint.length() as uint64)
        }
    }
    let (textsectionmap_sym, nsections) = textsectionmap(ctxt)
    let mutable moduledata = ldr.make_symbol_updater(ctxt.moduledata)
    let slice = function(sym: loader::Sym, len: uint64) {
        moduledata.add_addr(ctxt.target.arch, sym)
        moduledata.add_uint(ctxt.target.arch, len)
        moduledata.add_uint(ctxt.target.arch, len)
    }
    let slice_sym = function(sym: loader::Sym) {
        slice(sym, ldr.sym_size(sym) as uint64)
    }
    let nil_slice = function() {
        moduledata.add_uint(ctxt.target.arch, 0)
        moduledata.add_uint(ctxt.target.arch, 0)
        moduledata.add_uint(ctxt.target.arch, 0)
    }
    moduledata.add_addr(ctxt.target.arch, pcln.pcheader)
    slice_sym(pcln.funcnametab)
    slice(pcln.cutab, (ldr.sym_size(pcln.cutab) as uint64) / 4)
    slice_sym(pcln.filetab)
    slice_sym(pcln.pctab)
    slice_sym(pcln.pclntab)
    slice(pcln.pclntab, (pcln.nfunc + 1) as uint64)
    moduledata.add_addr(ctxt.target.arch, pcln.findfunctab)
    moduledata.add_addr(ctxt.target.arch, pcln.first_func)
    moduledata.add_addr_plus(ctxt.target.arch, pcln.last_func, ldr.sym_size(pcln.last_func))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.text", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.etext", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.noptrdata", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.enoptrdata", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.data", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.edata", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.bss", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.ebss", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.noptrbss", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.enoptrbss", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.covctrs", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.ecovctrs", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.end", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.gcdata", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.gcbss", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.types", 0))
    ctxt.moduledata_type_desc_offset = moduledata.size()
    moduledata.add_uint(ctxt.target.arch, 0)
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.etypes", 0))
    ctxt.moduledata_itab_offset = moduledata.size()
    moduledata.add_uint(ctxt.target.arch, 0)
    ctxt.moduledata_itab_size_offset = moduledata.size()
    moduledata.add_uint(ctxt.target.arch, 0)
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.rodata", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("go:func.*", 0))
    moduledata.add_addr(ctxt.target.arch, ldr.lookup("runtime.epclntab", 0))
    if ctxt.target.is_aix() and ctxt.target.is_external() {
        let add_ref = function(name: string) {
            let s = ldr.lookup(name, 0)
            if s == 0 {
                return
            }
            let (mutable r, _) = moduledata.add_rel(objabi::R_XCOFFREF)
            r.set_sym(s)
            r.reloc.set_siz(ctxt.target.arch.ptr_size as uint8)
        }
        add_ref("runtime.rodata")
        add_ref("runtime.erodata")
        add_ref("runtime.epclntab")
        add_ref("go:func.*")
        add_ref("go:buildid")
    }
    if ctxt.target.is_aix() {
        let mutable sb = ldr.create_sym_for_update("runtime.aixStaticDataBase", 0)
        sb.set_size(0)
        sb.add_addr(ctxt.target.arch, ldr.lookup("runtime.data", 0))
        sb.set_type(sym::SRODATA)
    }
    slice(textsectionmap_sym, nsections as uint64)
    {
        let ptab = ldr.lookup("go:plugin.tabs", 0)
        if ptab != 0 and ldr.attr_reachable(ptab) {
            ldr.set_attr_local(ptab, true)
            if ldr.sym_type(ptab) != sym::SRODATA {
                panic(fmt::sprintf("go:plugin.tabs is %v, not SRODATA", ldr.sym_type(ptab)))
            }
            let nentries = (ldr.data(ptab).length() / 8) as uint64
            slice(ptab, nentries)
        } else {
            nil_slice()
        }
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        addgostring(ctxt, ldr, moduledata, "go:link.thispluginpath", objabi::path_to_prefix(*flag_plugin_path))
        let mutable pkghashes = ldr.create_sym_for_update("go:link.pkghashes", 0)
        pkghashes.set_local(true)
        pkghashes.set_type(sym::SRODATA)
        for (i, l) in ctxt.library {
            addgostring(ctxt, ldr, pkghashes, fmt::sprintf("go:link.pkgname.%d", i), l.pkg)
            addgostring(ctxt, ldr, pkghashes, fmt::sprintf("go:link.pkglinkhash.%d", i), l.fingerprint[..] as string)
            let hash = ldr.lookup("go:link.pkghash." + l.pkg, 0)
            pkghashes.add_addr(ctxt.target.arch, hash)
        }
        slice(pkghashes.sym(), ctxt.library.length() as uint64)
    } else {
        moduledata.add_uint(ctxt.target.arch, 0)
        moduledata.add_uint(ctxt.target.arch, 0)
        nil_slice()
    }
    let t = ctxt.arch_syms.main_inittasks
    if t != 0 {
        moduledata.add_addr(ctxt.target.arch, t)
        moduledata.add_uint(ctxt.target.arch, (ldr.sym_size(t) / (ctxt.target.arch.ptr_size as int64)) as uint64)
        moduledata.add_uint(ctxt.target.arch, (ldr.sym_size(t) / (ctxt.target.arch.ptr_size as int64)) as uint64)
    } else {
        moduledata.add_uint(ctxt.target.arch, 0)
        moduledata.add_uint(ctxt.target.arch, 0)
        moduledata.add_uint(ctxt.target.arch, 0)
    }
    if ctxt.shlibs.length() > 0 {
        let mutable thismodulename = filepath::base(*flag_outfile)
        when ctxt.target.build_mode is {
            BUILD_MODE_EXE | BUILD_MODE_PIE => {
                thismodulename = "the executable"
            }
        }
        addgostring(ctxt, ldr, moduledata, "go:link.thismodulename", thismodulename)
        let mutable modulehashes = ldr.create_sym_for_update("go:link.abihashes", 0)
        modulehashes.set_local(true)
        modulehashes.set_type(sym::SRODATA)
        for (i, shlib) in ctxt.shlibs {
            let modulename = filepath::base(shlib.path)
            addgostring(ctxt, ldr, modulehashes, fmt::sprintf("go:link.libname.%d", i), modulename)
            addgostring(ctxt, ldr, modulehashes, fmt::sprintf("go:link.linkhash.%d", i), shlib.hash as string)
            let abihash = ldr.lookup_or_create_sym("go:link.abihash." + modulename, 0)
            ldr.set_attr_reachable(abihash, true)
            modulehashes.add_addr(ctxt.target.arch, abihash)
        }
        slice(modulehashes.sym(), ctxt.shlibs.length() as uint64)
    } else {
        moduledata.add_uint(ctxt.target.arch, 0)
        moduledata.add_uint(ctxt.target.arch, 0)
        nil_slice()
    }
    let hasmain = ctxt.target.build_mode == BUILD_MODE_EXE or ctxt.target.build_mode == BUILD_MODE_PIE
    if hasmain {
        moduledata.add_uint8(1)
    } else {
        moduledata.add_uint8(0)
    }
    let moduledatatype = ldr.lookup("type:runtime.moduledata", 0)
    moduledata.set_size(decodetype_size(ctxt.target.arch, ldr.data(moduledatatype)))
    moduledata.ext_sym_payload.grow(moduledata.size())
    let mutable lastmoduledatap = ldr.create_sym_for_update("runtime.lastmoduledatap", 0)
    if lastmoduledatap.type() != sym::SDYNIMPORT {
        lastmoduledatap.set_type(sym::SNOPTRDATA)
        lastmoduledatap.set_size(0)
        lastmoduledatap.set_data(nil)
        lastmoduledatap.add_addr(ctxt.target.arch, moduledata.sym())
    }
    return sym_group_type
}

// carrier_sym_by_type tracks carrier symbols and their sizes.
export let mutable carrier_sym_by_type: [struct { export sym: loader::Sym, export size: int64 }; 51] = ([struct { export sym: loader::Sym, export size: int64 }; 51])::zero()

function set_carrier_sym(typ: sym::SymKind, s: loader::Sym) {
    if carrier_sym_by_type[typ].sym != 0 {
        panic(fmt::sprintf("carrier symbol for type %v already set", typ))
    }
    carrier_sym_by_type[typ].sym = s
}

function set_carrier_size(typ: sym::SymKind, sz: int64) {
    if typ == sym::SXXX {
        panic("setCarrierSize(Sxxx)")
    }
    if carrier_sym_by_type[typ].size != 0 {
        panic(fmt::sprintf("carrier symbol size for type %v already set", typ))
    }
    carrier_sym_by_type[typ].size = sz
}

function is_static_tmp(name: string) -> boolean {
    return strings::contains(name, "." + obj::STATIC_NAME_PREFIX)
}

// Mangle function name with ABI information.
function mangle_abi_name(mutable ctxt: &Link, mutable ldr: &loader::Loader, x: loader::Sym, mutable name: string) -> string {
    if not buildcfg::experiment.flags.regabi_wrappers {
        return name
    }
    if ldr.sym_type(x).is_text() and ldr.sym_version(x) != sym::SYM_VER_ABI_INTERNAL and ldr.sym_version(x) < sym::SYM_VER_STATIC {
        {
            let s2 = ldr.lookup(name, sym::SYM_VER_ABI_INTERNAL)
            if s2 != 0 and ldr.sym_type(s2).is_text() {
                name = fmt::sprintf("%s.abi%d", name, ldr.sym_version(x))
            }
        }
    }
    if ctxt.target.is_shared() {
        if ldr.sym_type(x).is_text() and ldr.sym_version(x) == sym::SYM_VER_ABI_INTERNAL and not ldr.attr_cgo_export(x) and not strings::has_prefix(name, "type:") {
            name = fmt::sprintf("%s.abiinternal", name)
        }
    }
    return name
}

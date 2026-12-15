// Derived from Inferno utils/6l/obj.c and utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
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

// X 0.0.1 — src/cmd/internal/obj/sym.x
module obj

import cmd.internal.goobj
import cmd.internal.hash
import cmd.internal.objabi
import encoding.base64
import encoding.binary
import fmt
import internal.buildcfg
import log
import math
import sort
import sync

export function linknew(arch: &LinkArch) -> &Link {
    let mutable ctxt = &Link {}
    ctxt.statichash = ({string: &LSym})::new()
    ctxt.arch = arch
    ctxt.pathname = objabi::working_dir()
    {
        let err = ctxt.headtype.set(buildcfg::goos)
        if err != nil {
            log::fatalf("unknown goos %s", buildcfg::goos)
        }
    }
    ctxt.flag_optimize = true
    return ctxt
}

// Link.lookup_derived looks up or creates the symbol with name derived from symbol s.
// The resulting symbol will be static iff s is.
export function (mutable ctxt: &Link).lookup_derived(mutable s: &LSym, name: string) -> &LSym {
    if s.attribute.static() {
        return ctxt.lookup_static(name)
    }
    return ctxt.lookup(name)
}

// Link.lookup_static looks up the static symbol with name name.
// If it does not exist, it creates it.
export function (mutable ctxt: &Link).lookup_static(name: string) -> &LSym {
    let mutable s = ctxt.statichash[name]
    if s == nil {
        s = &LSym { name: name, attribute: ATTR_STATIC }
        ctxt.statichash[name] = s
    }
    return s
}

// Link.lookup_abi looks up a symbol with the given ABI.
// If it does not exist, it creates it.
export function (mutable ctxt: &Link).lookup_abi(name: string, abi: ABI) -> &LSym {
    return ctxt.lookup_abi_init(name, abi, nil)
}

// Link.lookup_abi_init looks up a symbol with the given ABI.
// If it does not exist, it creates it and
// passes it to init for one-time initialization.
export function (mutable ctxt: &Link).lookup_abi_init(name: string, abi: ABI, init: (&LSym) -> unit) -> &LSym {
    let mutable hash: &sync::Map = nil
    when abi is {
        ABI0 => {
            hash = &ctxt.hash
        }
        ABI_INTERNAL => {
            hash = &ctxt.funchash
        }
        _ => {
            panic("unknown ABI")
        }
    }
    let (mutable c, _) = hash.load(name)
    if c == nil {
        let mutable once = &SymOnce { sym: LSym { name: name } }
        once.sym.attribute.set_abi(abi)
        (c, _) = hash.load_or_store(name, once)
    }
    let mutable once = assert_as<&SymOnce>(c)
    if init != nil and not once.inited.load() {
        ctxt.hashmu.lock()
        if not once.inited.load() {
            init(&once.sym)
            once.inited.store(true)
        }
        ctxt.hashmu.unlock()
    }
    return &once.sym
}

// Link.lookup looks up the symbol with name name.
// If it does not exist, it creates it.
export function (mutable ctxt: &Link).lookup(name: string) -> &LSym {
    return ctxt.lookup_init(name, nil)
}

// Link.lookup_init looks up the symbol with name name.
// If it does not exist, it creates it and
// passes it to init for one-time initialization.
export function (mutable ctxt: &Link).lookup_init(name: string, init: (&LSym) -> unit) -> &LSym {
    let (mutable c, _) = ctxt.hash.load(name)
    if c == nil {
        let once = &SymOnce { sym: LSym { name: name } }
        (c, _) = ctxt.hash.load_or_store(name, once)
    }
    let mutable once = assert_as<&SymOnce>(c)
    if init != nil and not once.inited.load() {
        ctxt.hashmu.lock()
        if not once.inited.load() {
            init(&once.sym)
            once.inited.store(true)
        }
        ctxt.hashmu.unlock()
    }
    return &once.sym
}

function (ctxt: &Link).rodata_kind() -> (string, objabi::SymKind) {
    return ("", objabi::SRODATA)
}

export function (mutable ctxt: &Link).float32_sym(f: float32) -> &LSym {
    let (suffix, typ) = ctxt.rodata_kind()
    let i = math::float32bits(f)
    let name = fmt::sprintf("$f32.%08x%s", i, suffix)
    return ctxt.lookup_init(name, function(mutable s: &LSym) {
        s.size = 4
        s.align = 4
        s.write_float32(ctxt, 0, f)
        s.type = typ
        s.attribute.set(ATTR_LOCAL, true)
        s.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        ctxt.const_syms = ctxt.const_syms.appending(s)
    })
}

export function (mutable ctxt: &Link).float64_sym(f: float) -> &LSym {
    let (suffix, typ) = ctxt.rodata_kind()
    let i = math::float64bits(f)
    let name = fmt::sprintf("$f64.%016x%s", i, suffix)
    return ctxt.lookup_init(name, function(mutable s: &LSym) {
        s.size = 8
        s.align = ctxt.arch.arch.ptr_size as int16
        s.write_float64(ctxt, 0, f)
        s.type = typ
        s.attribute.set(ATTR_LOCAL, true)
        s.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        ctxt.const_syms = ctxt.const_syms.appending(s)
    })
}

export function (mutable ctxt: &Link).int32_sym(i: int64) -> &LSym {
    let (suffix, typ) = ctxt.rodata_kind()
    let name = fmt::sprintf("$i32.%08x%s", i as uint64, suffix)
    return ctxt.lookup_init(name, function(mutable s: &LSym) {
        s.size = 4
        s.align = 4
        s.write_int(ctxt, 0, 4, i)
        s.type = typ
        s.attribute.set(ATTR_LOCAL, true)
        s.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        ctxt.const_syms = ctxt.const_syms.appending(s)
    })
}

export function (mutable ctxt: &Link).int64_sym(i: int64) -> &LSym {
    let (suffix, typ) = ctxt.rodata_kind()
    let name = fmt::sprintf("$i64.%016x%s", i as uint64, suffix)
    return ctxt.lookup_init(name, function(mutable s: &LSym) {
        s.size = 8
        s.align = ctxt.arch.arch.ptr_size as int16
        s.write_int(ctxt, 0, 8, i)
        s.type = typ
        s.attribute.set(ATTR_LOCAL, true)
        s.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        ctxt.const_syms = ctxt.const_syms.appending(s)
    })
}

export function (mutable ctxt: &Link).int128_sym(hi: int64, lo: int64) -> &LSym {
    let (suffix, typ) = ctxt.rodata_kind()
    let name = fmt::sprintf("$i128.%016x%016x%s", hi as uint64, lo as uint64, suffix)
    return ctxt.lookup_init(name, function(mutable s: &LSym) {
        s.size = 16
        s.align = ctxt.arch.arch.ptr_size as int16
        if ctxt.arch.arch.byte_order == binary::little_endian {
            s.write_int(ctxt, 0, 8, lo)
            s.write_int(ctxt, 8, 8, hi)
        } else {
            s.write_int(ctxt, 0, 8, hi)
            s.write_int(ctxt, 8, 8, lo)
        }
        s.type = typ
        s.attribute.set(ATTR_LOCAL, true)
        s.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        ctxt.const_syms = ctxt.const_syms.appending(s)
    })
}

// Link.gc_locals_sym generates a content-addressable sym containing data.
export function (mutable ctxt: &Link).gc_locals_sym(data: [byte]) -> &LSym {
    let sum = hash::sum32(data)
    let str = base64::std_encoding.encode_to_string(sum[..<16])
    return ctxt.lookup_init(fmt::sprintf("gclocals·%s", str), function(mutable lsym: &LSym) {
        lsym.p = data
        lsym.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        lsym.align = 4
    })
}

// Assign index to symbols.
// asm is set to true if this is called by the assembler (i.e. not the compiler),
// in which case all the symbols are non-package (for now).
export function (mutable ctxt: &Link).number_syms() {
    if ctxt.pkgpath == "" {
        panic("NumberSyms called without package path")
    }
    if ctxt.headtype == objabi::HAIX {
        sort::slice_stable(ctxt.data, function(i: integer, j: integer) -> boolean {
            return ctxt.data[i].name < ctxt.data[j].name
        })
    }
    sort::slice(ctxt.const_syms, function(i: integer, j: integer) -> boolean {
        return ctxt.const_syms[i].name < ctxt.const_syms[j].name
    })
    ctxt.data = ctxt.data.extend(ctxt.const_syms)
    ctxt.const_syms = nil
    sort::slice(ctxt.seh_syms, function(i: integer, j: integer) -> boolean {
        return ctxt.seh_syms[i].name < ctxt.seh_syms[j].name
    })
    ctxt.data = ctxt.data.extend(ctxt.seh_syms)
    ctxt.seh_syms = nil
    ctxt.pkg_idx = ({string: int32})::new()
    ctxt.defs = ([&LSym])::with_length(0)
    ctxt.hashed64defs = ([&LSym])::with_length(0)
    ctxt.hasheddefs = ([&LSym])::with_length(0)
    ctxt.nonpkgdefs = ([&LSym])::with_length(0)
    let mutable idx: int32 = 0
    let mutable hashedidx: int32 = 0
    let mutable hashed64idx: int32 = 0
    let mutable nonpkgidx: int32 = 0
    ctxt.traverse_syms(TRAVERSE_DEFS | TRAVERSE_PCDATA, function(mutable s: &LSym) {
        if s.attribute.content_addressable() {
            if s.size <= 8 and s.r.length() == 0 and content_hash_section(s) == 0 {
                s.pkg_idx = goobj::PKG_IDX_HASHED64
                s.sym_idx = hashed64idx
                if hashed64idx != ctxt.hashed64defs.length() as int32 {
                    panic("bad index")
                }
                ctxt.hashed64defs = ctxt.hashed64defs.appending(s)
                hashed64idx += 1
            } else {
                s.pkg_idx = goobj::PKG_IDX_HASHED
                s.sym_idx = hashedidx
                if hashedidx != ctxt.hasheddefs.length() as int32 {
                    panic("bad index")
                }
                ctxt.hasheddefs = ctxt.hasheddefs.appending(s)
                hashedidx += 1
            }
        } else if is_non_pkg_sym(ctxt, s) {
            s.pkg_idx = goobj::PKG_IDX_NONE
            s.sym_idx = nonpkgidx
            if nonpkgidx != ctxt.nonpkgdefs.length() as int32 {
                panic("bad index")
            }
            ctxt.nonpkgdefs = ctxt.nonpkgdefs.appending(s)
            nonpkgidx += 1
        } else {
            s.pkg_idx = goobj::PKG_IDX_SELF
            s.sym_idx = idx
            if idx != ctxt.defs.length() as int32 {
                panic("bad index")
            }
            ctxt.defs = ctxt.defs.appending(s)
            idx += 1
        }
        s.attribute.set(ATTR_INDEXED, true)
    })
    let mutable ipkg = 1 as int32
    let nonpkgdef = nonpkgidx
    ctxt.traverse_syms(TRAVERSE_REFS | TRAVERSE_AUX, function(mutable rs: &LSym) {
        if rs.pkg_idx != goobj::PKG_IDX_INVALID {
            return
        }
        if not ctxt.flag_linkshared {
            {
                let i = goobj::builtin_idx(rs.name, rs.attribute.abi() as integer)
                if i != -1 and not rs.attribute.is_linkname() {
                    rs.pkg_idx = goobj::PKG_IDX_BUILTIN
                    rs.sym_idx = i as int32
                    rs.attribute.set(ATTR_INDEXED, true)
                    return
                }
            }
        }
        let pkg = rs.pkg
        if rs.attribute.content_addressable() {
            panic("hashed refs unsupported for now")
        }
        if pkg == "" or pkg == "\"\"" or pkg == "_" or not rs.attribute.indexed() {
            rs.pkg_idx = goobj::PKG_IDX_NONE
            rs.sym_idx = nonpkgidx
            rs.attribute.set(ATTR_INDEXED, true)
            if nonpkgidx != nonpkgdef + (ctxt.nonpkgrefs.length() as int32) {
                panic("bad index")
            }
            ctxt.nonpkgrefs = ctxt.nonpkgrefs.appending(rs)
            nonpkgidx += 1
            return
        }
        {
            let (k, ok) = ctxt.pkg_idx[pkg]
            if ok {
                rs.pkg_idx = k
                return
            }
        }
        rs.pkg_idx = ipkg
        ctxt.pkg_idx[pkg] = ipkg
        ipkg += 1
    })
}

// Returns whether s is a non-package symbol, which needs to be referenced
// by name instead of by index.
function is_non_pkg_sym(ctxt: &Link, mutable s: &LSym) -> boolean {
    if ctxt.is_asm and not s.attribute.static() {
        return true
    }
    if ctxt.flag_linkshared {
        return true
    }
    if s.pkg == "_" {
        return true
    }
    if s.attribute.duplicate_ok() {
        return true
    }
    return false
}

// STATIC_NAME_PREFIX is the prefix the front end applies to static temporary
// variables. When turned into LSyms, these can be tagged as static so
// as to avoid inserting them into the linker's name lookup tables.
export const STATIC_NAME_PREFIX = ".stmp_"

type TraverseFlag = uint32

const TRAVERSE_DEFS: TraverseFlag = 1

const TRAVERSE_REFS: TraverseFlag = 2

const TRAVERSE_AUX: TraverseFlag = 4

const TRAVERSE_PCDATA: TraverseFlag = 8

const TRAVERSE_ALL = TRAVERSE_DEFS | TRAVERSE_REFS | TRAVERSE_AUX | TRAVERSE_PCDATA

// Traverse symbols based on flag, call fn for each symbol.
function (mutable ctxt: &Link).traverse_syms(flag: TraverseFlag, fn: (&LSym) -> unit) {
    let fn_no_nil = function(s: &LSym) {
        if s != nil {
            fn(s)
        }
    }
    let lists: [[&LSym]] = [ctxt.text, ctxt.data]
    let files = ctxt.pos_table.file_table()
    for list in lists {
        for s in list {
            if flag & TRAVERSE_DEFS != 0 {
                fn(s)
            }
            if flag & TRAVERSE_REFS != 0 {
                for r in s.r {
                    fn_no_nil(r.sym)
                }
            }
            if flag & TRAVERSE_AUX != 0 {
                fn_no_nil(s.gotype)
                if s.type.is_text() {
                    let f = function(parent: &LSym, aux: &LSym) {
                        fn(aux)
                    }
                    ctxt.traverse_func_aux(flag, s, f, files)
                } else {
                    {
                        let v = s.var_info()
                        if v != nil {
                            fn_no_nil(v.dwarf_info_sym)
                        }
                    }
                }
            }
            if flag & TRAVERSE_PCDATA != 0 and s.type.is_text() {
                let fi = s.func().pcln
                fn_no_nil(fi.pcsp)
                fn_no_nil(fi.pcfile)
                fn_no_nil(fi.pcline)
                fn_no_nil(fi.pcinline)
                for d in fi.pcdata {
                    fn_no_nil(d)
                }
            }
        }
    }
}

function (mutable ctxt: &Link).traverse_func_aux(flag: TraverseFlag, mutable fsym: &LSym, fn: (&LSym, &LSym) -> unit, files: [string]) {
    let mutable fninfo = fsym.func()
    let pc = &fninfo.pcln
    if flag & TRAVERSE_AUX == 0 {
        panic("should not be here")
    }
    for d in pc.funcdata {
        if d != nil {
            fn(fsym, d)
        }
    }
    let mutable used_files = ([goobj::CUFileIndex])::with_capacity(pc.used_files.length())
    for f in pc.used_files.keys() {
        used_files = used_files.appending(f)
    }
    sort::slice(used_files, function(i: integer, j: integer) -> boolean {
        return used_files[i] < used_files[j]
    })
    for f in used_files {
        {
            let filesym = ctxt.lookup(files[f])
            if filesym != nil {
                fn(fsym, filesym)
            }
        }
    }
    for call in pc.inl_tree.nodes {
        if call.func != nil {
            fn(fsym, call.func)
        }
    }
    let mutable auxsyms: [&LSym] = [
        fninfo.dwarf_ranges_sym, fninfo.dwarf_loc_sym, fninfo.dwarf_debug_lines_sym,
        fninfo.dwarf_info_sym, fninfo.seh_unwind_info_sym
    ]
    {
        let wi = fninfo.wasm_import
        if wi != nil {
            auxsyms = auxsyms.appending(wi.aux_sym)
        }
    }
    {
        let we = fninfo.wasm_export
        if we != nil {
            auxsyms = auxsyms.appending(we.aux_sym)
        }
    }
    for s in auxsyms {
        if s == nil or s.size == 0 {
            continue
        }
        fn(fsym, s)
        if flag & TRAVERSE_REFS != 0 {
            for r in s.r {
                if r.sym != nil {
                    fn(s, r.sym)
                }
            }
        }
    }
}

// Traverse aux symbols, calling fn for each sym/aux pair.
function (mutable ctxt: &Link).traverse_aux_syms(flag: TraverseFlag, fn: (&LSym, &LSym) -> unit) {
    let lists: [[&LSym]] = [ctxt.text, ctxt.data]
    let files = ctxt.pos_table.file_table()
    for list in lists {
        for s in list {
            if s.gotype != nil {
                if flag & TRAVERSE_DEFS != 0 {
                    fn(s, s.gotype)
                }
            }
            if s.type.is_text() {
                ctxt.traverse_func_aux(flag, s, fn, files)
            } else {
                {
                    let v = s.var_info()
                    if v != nil and v.dwarf_info_sym != nil {
                        fn(s, v.dwarf_info_sym)
                    }
                }
            }
        }
    }
}

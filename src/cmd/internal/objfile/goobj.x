// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parsing of Go intermediate object files and archives.

// Translated from go1.27.5 src/cmd/internal/objfile/goobj.go
module objfile

import cmd.internal.archive
import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.sys
import debug.dwarf
import debug.gosym
import errors
import fmt
import io
import os

struct GoobjFile {
    goobj: &archive::GoObj,
    r: &goobj::Reader,
    f: &os::File,
    arch: &sys::Arch,
}

function open_go_file(mutable f: &os::File) -> (&File, Error) {
    let (a, err) = archive::parse(f, false)
    if err != nil {
        return (nil, err)
    }
    let mutable entries = ([&Entry])::with_capacity(a.entries.length())
    label 'l:
    for e in a.entries {
        when e.type is {
            archive::ENTRY_PKG_DEF | archive::ENTRY_SENTINEL_NON_OBJ => {
                continue
            }
            archive::ENTRY_GO_OBJ => {
                let o = e.obj
                let b = ([byte])::with_length(o.data.size)
                let (_, err) = f.read_at(b, o.data.offset)
                if err != nil {
                    return (nil, err)
                }
                let r = goobj::new_reader_from_bytes(b, false)
                let mutable arch: &sys::Arch = nil
                for a in sys::archs {
                    if a.name == e.obj.arch {
                        arch = a
                        break
                    }
                }
                entries = entries.appending(&Entry { name_field: e.name, raw: &GoobjFile { goobj: e.obj, r: r, f: f, arch: arch } })
                continue
            }
            archive::ENTRY_NATIVE_OBJ => {
                let nr = io::new_section_reader(f, e.data.offset, e.data.size)
                for try in openers {
                    {
                        let (raw, err) = try(nr)
                        if err == nil {
                            entries = entries.appending(&Entry { name_field: e.name, raw: raw })
                            continue 'l
                        }
                    }
                }
            }
        }
        return (nil, fmt::errorf("open %s: unrecognized archive member %s", f.name(), e.name))
    }
    return (&File { r: f, entries_field: entries }, nil)
}

function goobj_name(name: string, ver: integer) -> string {
    if ver == 0 {
        return name
    }
    return fmt::sprintf("%s<%d>", name, ver)
}

struct GoobjReloc {
    export off: int32,
    export size: uint8,
    export type: objabi::RelocType,
    export add: int64,
    export sym: string,
}

export function (r: GoobjReloc).string(insn_offset: uint64) -> string {
    let delta = (r.off as int64) - (insn_offset as int64)
    let s = fmt::sprintf("[%d:%d]%s", delta, delta + (r.size as int64), r.type)
    if r.sym != "" {
        if r.add != 0 {
            return fmt::sprintf("%s:%s+%d", s, r.sym, r.add)
        }
        return fmt::sprintf("%s:%s", s, r.sym)
    }
    if r.add != 0 {
        return fmt::sprintf("%s:%d", s, r.add)
    }
    return s
}

function (f: &GoobjFile).symbols() -> ([Sym], Error) {
    let mutable r = f.r
    let mutable syms: [Sym] = nil
    let nref_name = r.n_ref_name()
    let mutable ref_names = ({goobj::SymRef: string})::with_capacity(nref_name)
    {
        let mutable i = 0
        while i < nref_name {
            let mutable rn = r.ref_name(i)
            ref_names[rn.sym()] = rn.name(r)
            i += 1
        }
    }
    let abi_to_ver = function(abi: uint16) -> integer {
        let mutable ver: integer = 0
        if abi == goobj::SYM_AB_ISTATIC {
            ver = 1
        }
        return ver
    }
    let resolve_sym_ref = function(s: goobj::SymRef) -> string {
        let mutable i: uint32 = 0
        {
            let p = s.pkg_idx
            when p is {
                goobj::PKG_IDX_INVALID => {
                    if s.sym_idx != 0 {
                        panic("bad sym ref")
                    }
                    return ""
                }
                goobj::PKG_IDX_HASHED64 => {
                    i = s.sym_idx + (r.n_sym() as uint32)
                }
                goobj::PKG_IDX_HASHED => {
                    i = s.sym_idx + ((r.n_sym() + r.n_hashed64def()) as uint32)
                }
                goobj::PKG_IDX_NONE => {
                    i = s.sym_idx + ((r.n_sym() + r.n_hashed64def() + r.n_hasheddef()) as uint32)
                }
                goobj::PKG_IDX_BUILTIN => {
                    let (name, abi) = goobj::builtin_name(s.sym_idx as integer)
                    return goobj_name(name, abi)
                }
                goobj::PKG_IDX_SELF => {
                    i = s.sym_idx
                }
                _ => {
                    return ref_names[s]
                }
            }
        }
        let mutable sym = r.sym(i)
        return goobj_name(sym.name(r), abi_to_ver(sym.abi()))
    }
    let ndef = (r.n_sym() + r.n_hashed64def() + r.n_hasheddef() + r.n_nonpkgdef()) as uint32
    {
        let mutable i = 0 as uint32
        while i < ndef {
            let mutable osym = r.sym(i)
            if osym.name(r) == "" {
                i += 1
                continue
            }
            let mutable name = osym.name(r)
            let ver = osym.abi()
            name = goobj_name(name, abi_to_ver(ver))
            let typ = osym.type() as objabi::SymKind
            let mutable code: character = '?'
            when typ is {
                objabi::STEXT | objabi::STEXTFIPS => {
                    code = 'T'
                }
                objabi::SRODATA | objabi::SRODATAFIPS => {
                    code = 'R'
                }
                objabi::SNOPTRDATA | objabi::SNOPTRDATAFIPS | objabi::SDATA | objabi::SDATAFIPS => {
                    code = 'D'
                }
                objabi::SBSS | objabi::SNOPTRBSS | objabi::STLSBSS => {
                    code = 'B'
                }
            }
            if ver >= goobj::SYM_AB_ISTATIC {
                code += 'a' - 'A'
            }
            let mutable sym = Sym { name: name, addr: r.data_off(i) as uint64, size: osym.siz() as int64, code: code }
            let mutable relocs = r.relocs(i)
            sym.relocs = ([Reloc])::with_length(relocs.length())
            for j in 0..<relocs.length() {
                let mutable rel = &relocs[j]
                sym.relocs[j] = Reloc { addr: (r.data_off(i) as uint64) + (rel.off() as uint64), size: rel.siz() as uint64, stringer: GoobjReloc {
                    off: rel.off(),
                    size: rel.siz(),
                    type: rel.type() as objabi::RelocType,
                    add: rel.add(),
                    sym: resolve_sym_ref(rel.sym()),
                } }
            }
            syms = syms.appending(sym)
            i += 1
        }
    }
    let n = ndef + (r.n_nonpkgref() as uint32)
    {
        let mutable i = ndef
        while i < n {
            let mutable osym = r.sym(i)
            let sym = Sym { name: osym.name(r), code: 'U' }
            syms = syms.appending(sym)
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < nref_name {
            let mutable rn = r.ref_name(i)
            let sym = Sym { name: rn.name(r), code: 'U' }
            syms = syms.appending(sym)
            i += 1
        }
    }
    return (syms, nil)
}

function (f: &GoobjFile).pcln() -> (uint64, [byte], Error) {
    return (0, nil, fmt::errorf("pcln not available in go object file"))
}

// GoobjFile.pc_to_line returns the file name, line, and function data for the given pc.
// Returns "",0,nil if unknown.
// This function implements the Liner interface in preference to pcln() above.
export function (f: &GoobjFile).pc_to_line(pc: uint64) -> (string, integer, &gosym::Func) {
    let mutable r = f.r
    if f.arch == nil {
        return ("", 0, nil)
    }
    let get_sym_data = function(s: goobj::SymRef) -> [byte] {
        if s.pkg_idx != goobj::PKG_IDX_HASHED {
            panic("not supported")
        }
        let i = s.sym_idx + ((r.n_sym() + r.n_hashed64def()) as uint32)
        return r.bytes_at(r.data_off(i), r.data_size(i))
    }
    let ndef = (r.n_sym() + r.n_hashed64def() + r.n_hasheddef() + r.n_nonpkgdef()) as uint32
    {
        let mutable i = 0 as uint32
        while i < ndef {
            let mutable osym = r.sym(i)
            let addr = r.data_off(i) as uint64
            if pc < addr or pc >= addr + (osym.siz() as uint64) {
                i += 1
                continue
            }
            let mutable pcfile_sym = goobj::SymRef {}
            let mutable pcline_sym = goobj::SymRef {}
            for a in r.auxs(i) {
                when a.type() is {
                    goobj::AUX_PCFILE => {
                        pcfile_sym = a.sym()
                    }
                    goobj::AUX_PCLINE => {
                        pcline_sym = a.sym()
                    }
                }
            }
            if pcfile_sym.is_zero() or pcline_sym.is_zero() {
                i += 1
                continue
            }
            let pcline = get_sym_data(pcline_sym)
            let line = pc_value(pcline, pc - addr, f.arch) as integer
            let pcfile = get_sym_data(pcfile_sym)
            let file_id = pc_value(pcfile, pc - addr, f.arch)
            let file_name = r.file(file_id as integer)
            return (file_name, line, &gosym::Func { sym: &gosym::Sym { name: osym.name(r) } })
            i += 1
        }
    }
    return ("", 0, nil)
}

// pc_value looks up the given PC in a pc value table. target is the
// offset of the pc from the entry point.
function pc_value(mutable tab: [byte], target: uint64, arch: &sys::Arch) -> int32 {
    let mutable val = (-1) as int32
    let mutable pc: uint64 = 0
    while step(&tab, &pc, &val, pc == 0, arch) {
        if target < pc {
            return val
        }
    }
    return -1
}

// step advances to the next pc, value pair in the encoded table.
function step(p: &[byte], mutable pc: &uint64, mutable val: &int32, first: boolean, arch: &sys::Arch) -> boolean {
    let mutable uvdelta = readvarint(p)
    if uvdelta == 0 and not first {
        return false
    }
    if uvdelta & 1 != 0 {
        uvdelta = ~(uvdelta >> 1)
    } else {
        uvdelta >>= 1
    }
    let vdelta = uvdelta as int32
    let pcdelta = readvarint(p) * (arch.min_lc as uint32)
    *pc += pcdelta as uint64
    *val += vdelta
    return true
}

// readvarint reads, removes, and returns a varint from *p.
function readvarint(mutable p: &[byte]) -> uint32 {
    let mutable v: uint32 = 0
    let mutable shift: uint32 = 0
    let mutable s = *p
    {
        shift = 0
        loop {
            let b = s[0]
            s = s[1..]
            v |= ((b as uint32) & 0x7F) << shift
            if b & 0x80 == 0 {
                break
            }
            shift += 7
        }
    }
    *p = s
    return v
}

// We treat the whole object file as the text section.
function (mutable f: &GoobjFile).text() -> (uint64, [byte], Error) {
    let text_start: uint64 = 0
    let mutable text: [byte] = nil
    let mutable err: Error = nil
    text = ([byte])::with_length(f.goobj.data.size)
    (_, err) = f.f.read_at(text, f.goobj.data.offset)
    return (text_start, text, err)
}

function (f: &GoobjFile).goarch() -> string {
    return f.goobj.arch
}

function (f: &GoobjFile).load_address() -> (uint64, Error) {
    return (0, fmt::errorf("unknown load address"))
}

function (f: &GoobjFile).dwarf() -> (&dwarf::Data, Error) {
    return (nil, errors::new("no DWARF data in go object file"))
}

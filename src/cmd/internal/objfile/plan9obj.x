// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parsing of Plan 9 a.out executables.

// Translated from go1.27.5 src/cmd/internal/objfile/plan9obj.go
module objfile

import debug.dwarf
import debug.plan9obj
import errors
import fmt
import io
import slices
import sort

let valid_sym_type = { 'T': true, 't': true, 'D': true, 'd': true, 'B': true, 'b': true }

struct Plan9File {
    plan9: &plan9obj::File,
}

function open_plan9(r: io::ReaderAt) -> (RawFile, Error) {
    let (f, err) = plan9obj::new_file(r)
    if err != nil {
        return (nil, err)
    }
    return (&Plan9File { plan9: f }, nil)
}

function (mutable f: &Plan9File).symbols() -> ([Sym], Error) {
    let (plan9_syms, err) = f.plan9.symbols()
    if err != nil {
        return (nil, err)
    }
    let mutable addrs: [uint64] = nil
    for s in plan9_syms {
        if not valid_sym_type[s.type] {
            continue
        }
        addrs = addrs.appending(s.value)
    }
    slices::sort(addrs)
    let mutable syms: [Sym] = nil
    for s in plan9_syms {
        if not valid_sym_type[s.type] {
            continue
        }
        let mutable sym = Sym { addr: s.value, name: s.name, code: s.type }
        let i = sort::search(addrs.length(), function(x: integer) -> boolean {
            return addrs[x] > s.value
        })
        if i < addrs.length() {
            sym.size = (addrs[i] - s.value) as int64
        }
        syms = syms.appending(sym)
    }
    return (syms, nil)
}

function (f: &Plan9File).pcln() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable pclntab: [byte] = nil
    let mutable err: Error = nil
    text_start = f.plan9.file_header.load_address + f.plan9.file_header.hdr_size
    {
        (pclntab, err) = load_plan9_table(f.plan9, "runtime.pclntab", "runtime.epclntab")
        if err != nil {
            let mutable err2: Error = nil
            {
                (pclntab, err2) = load_plan9_table(f.plan9, "pclntab", "epclntab")
                if err2 != nil {
                    return (0, nil, err)
                }
            }
        }
    }
    return (text_start, pclntab, nil)
}

function (mutable f: &Plan9File).text() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable text: [byte] = nil
    let mutable err: Error = nil
    let mutable sect = f.plan9.section("text")
    if sect == nil {
        return (0, nil, fmt::errorf("text section not found"))
    }
    text_start = f.plan9.file_header.load_address + f.plan9.file_header.hdr_size
    (text, err) = sect.data()
    return (text_start, text, err)
}

function find_plan9_symbol(mutable f: &plan9obj::File, name: string) -> (&plan9obj::Sym, Error) {
    let (syms, err) = f.symbols()
    if err != nil {
        return (nil, err)
    }
    for s in syms {
        if s.name != name {
            continue
        }
        return (&s, nil)
    }
    return (nil, fmt::errorf("no %s symbol found", name))
}

function load_plan9_table(mutable f: &plan9obj::File, sname: string, ename: string) -> ([byte], Error) {
    let (ssym, mutable err) = find_plan9_symbol(f, sname)
    if err != nil {
        return (nil, err)
    }
    let mutable esym: &plan9obj::Sym = nil
    (esym, err) = find_plan9_symbol(f, ename)
    if err != nil {
        return (nil, err)
    }
    let mutable sect = f.section("text")
    if sect == nil {
        return (nil, err)
    }
    let mutable data: [byte] = nil
    (data, err) = sect.data()
    if err != nil {
        return (nil, err)
    }
    let text_start = f.file_header.load_address + f.file_header.hdr_size
    return (data[ssym.value - text_start..<esym.value - text_start], nil)
}

function (f: &Plan9File).goarch() -> string {
    when f.plan9.file_header.magic is {
        plan9obj::MAGIC386 => {
            return "386"
        }
        plan9obj::MAGIC_AMD64 => {
            return "amd64"
        }
        plan9obj::MAGIC_ARM => {
            return "arm"
        }
    }
    return ""
}

function (f: &Plan9File).load_address() -> (uint64, Error) {
    return (0, fmt::errorf("unknown load address"))
}

function (f: &Plan9File).dwarf() -> (&dwarf::Data, Error) {
    return (nil, errors::new("no DWARF data in Plan 9 file"))
}

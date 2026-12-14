// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parsing of Mach-O executables (OS X).

// Translated from go1.27.5 src/cmd/internal/objfile/macho.go
module objfile

import debug.dwarf
import debug.macho
import fmt
import io
import slices
import sort

const STAB_TYPE_MASK = 0xe0

struct MachoFile {
    macho: &macho::File,
}

function open_macho(r: io::ReaderAt) -> (RawFile, Error) {
    let (f, err) = macho::new_file(r)
    if err != nil {
        return (nil, err)
    }
    return (&MachoFile { macho: f }, nil)
}

function (f: &MachoFile).symbols() -> ([Sym], Error) {
    if f.macho.symtab == nil {
        return (nil, nil)
    }
    let mutable addrs: [uint64] = nil
    for s in f.macho.symtab.syms {
        if s.type & STAB_TYPE_MASK == 0 {
            addrs = addrs.appending(s.value)
        }
    }
    slices::sort(addrs)
    let mutable syms: [Sym] = nil
    for s in f.macho.symtab.syms {
        if s.type & STAB_TYPE_MASK != 0 {
            continue
        }
        let mutable sym = Sym { name: s.name, addr: s.value, code: '?' }
        let i = sort::search(addrs.length(), function(x: integer) -> boolean {
            return addrs[x] > s.value
        })
        if i < addrs.length() {
            sym.size = (addrs[i] - s.value) as int64
        }
        if s.sect == 0 {
            sym.code = 'U'
        } else if s.sect as integer <= f.macho.sections.length() {
            let sect = f.macho.sections[s.sect - 1]
            when sect.section_header.seg is {
                "__TEXT" | "__DATA_CONST" => {
                    sym.code = 'R'
                }
                "__DATA" => {
                    sym.code = 'D'
                }
            }
            when sect.section_header.seg + " " + sect.section_header.name is {
                "__TEXT __text" => {
                    sym.code = 'T'
                }
                "__DATA __bss" | "__DATA __noptrbss" => {
                    sym.code = 'B'
                }
            }
        }
        syms = syms.appending(sym)
    }
    return (syms, nil)
}

function (mutable f: &MachoFile).pcln() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable pclntab: [byte] = nil
    let mutable err: Error = nil
    {
        let sect = f.macho.section("__text")
        if sect != nil {
            text_start = sect.section_header.addr
        }
    }
    {
        let mutable sect = f.macho.section("__gopclntab")
        if sect != nil {
            {
                (pclntab, err) = sect.data()
                if err != nil {
                    return (0, nil, err)
                }
            }
        }
    }
    return (text_start, pclntab, nil)
}

function (mutable f: &MachoFile).text() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable text: [byte] = nil
    let mutable err: Error = nil
    let mutable sect = f.macho.section("__text")
    if sect == nil {
        return (0, nil, fmt::errorf("text section not found"))
    }
    text_start = sect.section_header.addr
    (text, err) = sect.data()
    return (text_start, text, err)
}

function (f: &MachoFile).goarch() -> string {
    when f.macho.file_header.cpu is {
        macho::CPU386 => {
            return "386"
        }
        macho::CPU_AMD64 => {
            return "amd64"
        }
        macho::CPU_ARM => {
            return "arm"
        }
        macho::CPU_ARM64 => {
            return "arm64"
        }
        macho::CPU_PPC64 => {
            return "ppc64"
        }
    }
    return ""
}

function (mutable f: &MachoFile).load_address() -> (uint64, Error) {
    {
        let seg = f.macho.segment("__TEXT")
        if seg != nil {
            return (seg.segment_header.addr, nil)
        }
    }
    return (0, fmt::errorf("unknown load address"))
}

function (mutable f: &MachoFile).dwarf() -> (&dwarf::Data, Error) {
    return f.macho.dwarf()
}

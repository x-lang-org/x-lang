// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parsing of PE executables (Microsoft Windows).

// Translated from go1.27.5 src/cmd/internal/objfile/pe.go
module objfile

import debug.dwarf
import debug.pe
import fmt
import io
import slices
import sort

struct PeFile {
    pe: &pe::File,
}

function open_pe(r: io::ReaderAt) -> (RawFile, Error) {
    let (f, err) = pe::new_file(r)
    if err != nil {
        return (nil, err)
    }
    return (&PeFile { pe: f }, nil)
}

function (mutable f: &PeFile).symbols() -> ([Sym], Error) {
    let mutable addrs: [uint64] = nil
    let (image_base, _) = f.image_base()
    let mutable bss_addr: uint32 = 0
    let mutable bss_section_number: int16 = 0
    for s in f.pe.symbols {
        if s.name == "runtime.bss" {
            bss_addr = s.value
            bss_section_number = s.section_number
            break
        }
    }
    let mutable syms: [Sym] = nil
    for s in f.pe.symbols {
        const N_UNDEF = 0
        const N_ABS = -1
        const N_DEBUG = -2
        let mutable sym = Sym { name: s.name, addr: s.value as uint64, code: '?' }
        when s.section_number is {
            N_UNDEF => {
                sym.code = 'U'
            }
            N_ABS => {
                sym.code = 'C'
            }
            N_DEBUG => {
                sym.code = '?'
            }
            _ => {
                if s.section_number < 0 or f.pe.sections.length() < s.section_number as integer {
                    return (nil, fmt::errorf("invalid section number in symbol table"))
                }
                let sect = f.pe.sections[s.section_number - 1]
                const TEXT = 0x20
                const DATA = 0x40
                const BSS = 0x80
                const PERM_W = 0x80000000
                let ch = sect.section_header.characteristics
                when {
                    ch & TEXT != 0 => {
                        sym.code = 'T'
                    }
                    ch & DATA != 0 => {
                        if ch & PERM_W == 0 {
                            sym.code = 'R'
                        } else if bss_section_number == s.section_number and bss_addr > 0 and s.value >= bss_addr {
                            sym.code = 'B'
                        } else if s.value >= sect.section_header.size {
                            sym.code = 'B'
                        } else {
                            sym.code = 'D'
                        }
                    }
                    ch & BSS != 0 => {
                        sym.code = 'B'
                    }
                }
                sym.addr += image_base + (sect.section_header.virtual_address as uint64)
            }
        }
        syms = syms.appending(sym)
        addrs = addrs.appending(sym.addr)
    }
    slices::sort(addrs)
    for i in 0..<syms.length() {
        let j = sort::search(addrs.length(), function(x: integer) -> boolean {
            return addrs[x] > syms[i].addr
        })
        if j < addrs.length() {
            syms[i].size = (addrs[j] - syms[i].addr) as int64
        }
    }
    return (syms, nil)
}

function (mutable f: &PeFile).pcln() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable pclntab: [byte] = nil
    let mutable err: Error = nil
    let mutable image_base: uint64 = 0
    (image_base, err) = f.image_base()
    if err != nil {
        return (0, nil, err)
    }
    {
        let sect = f.pe.section(".text")
        if sect != nil {
            text_start = image_base + (sect.section_header.virtual_address as uint64)
        }
    }
    {
        (pclntab, err) = load_pe_table(f.pe, "runtime.pclntab", "runtime.epclntab")
        if err != nil {
            let mutable err2: Error = nil
            {
                (pclntab, err2) = load_pe_table(f.pe, "pclntab", "epclntab")
                if err2 != nil {
                    return (0, nil, err)
                }
            }
        }
    }
    return (text_start, pclntab, nil)
}

function (mutable f: &PeFile).text() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable text: [byte] = nil
    let mutable err: Error = nil
    let mutable image_base: uint64 = 0
    (image_base, err) = f.image_base()
    if err != nil {
        return (0, nil, err)
    }
    let mutable sect = f.pe.section(".text")
    if sect == nil {
        return (0, nil, fmt::errorf("text section not found"))
    }
    text_start = image_base + (sect.section_header.virtual_address as uint64)
    (text, err) = sect.data()
    return (text_start, text, err)
}

function find_pe_symbol(f: &pe::File, name: string) -> (&pe::Symbol, Error) {
    for s in f.symbols {
        if s.name != name {
            continue
        }
        if s.section_number <= 0 {
            return (nil, fmt::errorf("symbol %s: invalid section number %d", name, s.section_number))
        }
        if f.sections.length() < s.section_number as integer {
            return (nil, fmt::errorf("symbol %s: section number %d is larger than max %d", name, s.section_number, f.sections.length()))
        }
        return (s, nil)
    }
    return (nil, fmt::errorf("no %s symbol found", name))
}

function load_pe_table(f: &pe::File, sname: string, ename: string) -> ([byte], Error) {
    let (ssym, mutable err) = find_pe_symbol(f, sname)
    if err != nil {
        return (nil, err)
    }
    let mutable esym: &pe::Symbol = nil
    (esym, err) = find_pe_symbol(f, ename)
    if err != nil {
        return (nil, err)
    }
    if ssym.section_number != esym.section_number {
        return (nil, fmt::errorf("%s and %s symbols must be in the same section", sname, ename))
    }
    let mutable sect = f.sections[ssym.section_number - 1]
    let mutable data: [byte] = nil
    (data, err) = sect.data()
    if err != nil {
        return (nil, err)
    }
    return (data[ssym.value..<esym.value], nil)
}

function (f: &PeFile).goarch() -> string {
    when f.pe.file_header.machine is {
        pe::IMAGE_FILE_MACHINE_I386 => {
            return "386"
        }
        pe::IMAGE_FILE_MACHINE_AMD64 => {
            return "amd64"
        }
        pe::IMAGE_FILE_MACHINE_ARM64 => {
            return "arm64"
        }
        _ => {
            return ""
        }
    }
}

function (mutable f: &PeFile).load_address() -> (uint64, Error) {
    return f.image_base()
}

function (f: &PeFile).image_base() -> (uint64, Error) {
    when f.pe.optional_header is {
        &pe::OptionalHeader32 as oh => {
            return (oh.image_base as uint64, nil)
        }
        &pe::OptionalHeader64 as oh => {
            return (oh.image_base, nil)
        }
        _ => {
            return (0, fmt::errorf("pe file format not recognized"))
        }
    }
}

function (mutable f: &PeFile).dwarf() -> (&dwarf::Data, Error) {
    return f.pe.dwarf()
}

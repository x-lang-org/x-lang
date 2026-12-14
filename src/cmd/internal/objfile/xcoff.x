// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parsing of XCOFF executable (AIX)

// Translated from go1.27.5 src/cmd/internal/objfile/xcoff.go
module objfile

import debug.dwarf
import fmt
import internal.xcoff
import io
import unicode

struct XcoffFile {
    xcoff: &xcoff::File,
}

function open_xcoff(r: io::ReaderAt) -> (RawFile, Error) {
    let (f, err) = xcoff::new_file(r)
    if err != nil {
        return (nil, err)
    }
    return (&XcoffFile { xcoff: f }, nil)
}

function (f: &XcoffFile).symbols() -> ([Sym], Error) {
    let mutable syms: [Sym] = nil
    for s in f.xcoff.symbols {
        const N_UNDEF = 0
        const N_ABS = -1
        const N_DEBUG = -2
        let mutable sym = Sym { name: s.name, addr: s.value, code: '?' }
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
                if s.section_number < 0 or f.xcoff.sections.length() < s.section_number {
                    return (nil, fmt::errorf("invalid section number in symbol table"))
                }
                let sect = f.xcoff.sections[s.section_number - 1]
                sym.addr += sect.section_header.virtual_address
                if s.aux_c_sect.symbol_type & 0x3 == xcoff::XTY_LD {
                    sym.size = s.aux_fcn.size
                } else {
                    sym.size = s.aux_c_sect.length
                }
                sym.size = s.aux_c_sect.length
                when sect.section_header.type is {
                    xcoff::STYP_TEXT => {
                        if s.aux_c_sect.storage_mapping_class == xcoff::XMC_RO {
                            sym.code = 'R'
                        } else {
                            sym.code = 'T'
                        }
                    }
                    xcoff::STYP_DATA => {
                        sym.code = 'D'
                    }
                    xcoff::STYP_BSS => {
                        sym.code = 'B'
                    }
                }
                if s.storage_class == xcoff::C_HIDEXT {
                    sym.code = unicode::to_lower(sym.code)
                }
            }
        }
        syms = syms.appending(sym)
    }
    return (syms, nil)
}

function (mutable f: &XcoffFile).pcln() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable pclntab: [byte] = nil
    let mutable err: Error = nil
    {
        let sect = f.xcoff.section(".text")
        if sect != nil {
            text_start = sect.section_header.virtual_address
        }
    }
    {
        (pclntab, err) = load_xcoff_table(f.xcoff, "runtime.pclntab", "runtime.epclntab")
        if err != nil {
            return (0, nil, err)
        }
    }
    return (text_start, pclntab, nil)
}

function (mutable f: &XcoffFile).text() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable text: [byte] = nil
    let mutable err: Error = nil
    let mutable sect = f.xcoff.section(".text")
    if sect == nil {
        return (0, nil, fmt::errorf("text section not found"))
    }
    text_start = sect.section_header.virtual_address
    (text, err) = sect.data()
    return (text_start, text, err)
}

function find_xcoff_symbol(f: &xcoff::File, name: string) -> (&xcoff::Symbol, Error) {
    for s in f.symbols {
        if s.name != name {
            continue
        }
        if s.section_number <= 0 {
            return (nil, fmt::errorf("symbol %s: invalid section number %d", name, s.section_number))
        }
        if f.sections.length() < s.section_number {
            return (nil, fmt::errorf("symbol %s: section number %d is larger than max %d", name, s.section_number, f.sections.length()))
        }
        return (s, nil)
    }
    return (nil, fmt::errorf("no %s symbol found", name))
}

function load_xcoff_table(f: &xcoff::File, sname: string, ename: string) -> ([byte], Error) {
    let (ssym, mutable err) = find_xcoff_symbol(f, sname)
    if err != nil {
        return (nil, err)
    }
    let mutable esym: &xcoff::Symbol = nil
    (esym, err) = find_xcoff_symbol(f, ename)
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

function (f: &XcoffFile).goarch() -> string {
    when f.xcoff.file_header.target_machine is {
        xcoff::U802_TOCMAGIC => {
            return "ppc"
        }
        xcoff::U64_TOCMAGIC => {
            return "ppc64"
        }
    }
    return ""
}

function (f: &XcoffFile).load_address() -> (uint64, Error) {
    return (0, fmt::errorf("unknown load address"))
}

function (mutable f: &XcoffFile).dwarf() -> (&dwarf::Data, Error) {
    return f.xcoff.dwarf()
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package loadxcoff implements a XCOFF file reader.

// Translated from go1.27.5 src/cmd/link/internal/loadxcoff/ldxcoff.go
module loadxcoff

import cmd.internal.bio
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import errors
import fmt
import internal.xcoff

// LdSection is an XCOFF section with its symbols.
struct LdSection {
    export section: xcoff::Section,
    sym: loader::Sym,
}

export function (self_recv: &LdSection).data() -> ([byte], Error) {
    return self_recv.section.data()
}

export function (self_recv: LdSection).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.section.reader_at.read_at(p, off)
}

// XcoffBiobuf makes bio.Reader look like io.ReaderAt.
type XcoffBiobuf = bio::Reader

export function (mutable f: &XcoffBiobuf).read_at(p: [byte], off: int64) -> (integer, Error) {
    let ret = (f as &bio::Reader).must_seek(off, 0)
    if ret < 0 {
        return (0, errors::new("fail to seek"))
    }
    let (n, err) = f.reader.read(p)
    if err != nil {
        return (0, err)
    }
    return (n, nil)
}

// loads the Xcoff file pn from f.
// Symbols are written into loader, and a slice of the text symbols is returned.
export function load(mutable l: &loader::Loader, arch: &sys::Arch, local_sym_version: integer, input: &bio::Reader, pkg: string, length: int64, pn: string) -> ([loader::Sym], Error) {
    let mutable textp: [loader::Sym] = nil
    let mutable err: Error = nil
    let errorf = function(str: string, args: [any]...) -> ([loader::Sym], Error) {
        return (nil, fmt::errorf("loadxcoff: %v: %v", pn, fmt::sprintf(str, args...)))
    }
    let mutable ld_sections: [&LdSection] = nil
    let mutable f: &xcoff::File = nil
    (f, err) = xcoff::new_file(input as &XcoffBiobuf)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    for sect in f.sections {
        if sect.section_header.type < xcoff::STYP_TEXT or sect.section_header.type > xcoff::STYP_BSS {
            continue
        }
        let mutable lds = &LdSection {}
        lds.section = *sect
        let name = fmt::sprintf("%s(%s)", pkg, lds.section.section_header.name)
        let symbol = l.lookup_or_create_sym(name, local_sym_version)
        let mutable s = l.make_symbol_updater(symbol)
        when lds.section.section_header.type is {
            xcoff::STYP_TEXT => {
                s.set_type(sym::STEXT)
            }
            xcoff::STYP_DATA => {
                s.set_type(sym::SNOPTRDATA)
            }
            xcoff::STYP_BSS => {
                s.set_type(sym::SNOPTRBSS)
            }
            _ => {
                return errorf("unrecognized section type 0x%x", lds.section.section_header.type)
            }
        }
        s.set_size(lds.section.section_header.size as int64)
        if s.type() != sym::SNOPTRBSS {
            let (data, err) = lds.section.data()
            if err != nil {
                return (nil, err)
            }
            s.set_data(data)
        }
        lds.sym = symbol
        ld_sections = ld_sections.appending(lds)
    }
    for sx in f.symbols {
        let (stype, errmsg) = get_symbol_type(f, sx)
        if errmsg != "" {
            return errorf("error reading symbol %s: %s", sx.name, errmsg)
        }
        if stype == sym::SXXX {
            continue
        }
        let s = l.lookup_or_create_sym(sx.name, 0)
        if l.sym_type(s).is_text() {
            if l.attr_on_list(s) {
                return errorf("symbol %s listed multiple times", l.sym_name(s))
            }
            l.set_attr_on_list(s, true)
            textp = textp.appending(s)
        }
    }
    for sect in ld_sections {
        if sect.section.section_header.type != xcoff::STYP_TEXT and sect.section.section_header.type != xcoff::STYP_DATA {
            continue
        }
        let mutable sb = l.make_symbol_updater(sect.sym)
        for rx in sect.section.relocs {
            let r_sym = l.lookup_or_create_cgo_export(rx.symbol.name, 0)
            if rx.virtual_address as int32 as uint64 != rx.virtual_address {
                return errorf("virtual address of a relocation is too big: 0x%x", rx.virtual_address)
            }
            let r_off = rx.virtual_address as int32
            let mutable r_size: uint8 = 0
            let mutable r_type: objabi::RelocType = 0
            let mutable r_add: int64 = 0
            when rx.type is {
                xcoff::R_POS => {
                    if rx.length != 64 {
                        return errorf("section %s: relocation R_POS has length different from 64: %d", sect.section.section_header.name, rx.length)
                    }
                    r_size = 8
                    r_type = objabi::R_CONST
                    r_add = rx.symbol.value as int64
                }
                xcoff::R_RBR => {
                    r_size = 4
                    r_type = objabi::R_CALLPOWER
                    r_add = 0
                }
                _ => {
                    return errorf("section %s: unknown relocation of type 0x%x", sect.section.section_header.name, rx.type)
                }
            }
            let (mutable r, _) = sb.add_rel(r_type)
            r.reloc.set_off(r_off)
            r.reloc.set_siz(r_size)
            r.set_sym(r_sym)
            r.reloc.set_add(r_add)
        }
    }
    return (textp, nil)
}

// Convert symbol xcoff type to sym.SymKind
// Returns nil if this shouldn't be added into loader (like .file or .dw symbols )
function get_symbol_type(f: &xcoff::File, s: &xcoff::Symbol) -> (sym::SymKind, string) {
    if s.section_number == -2 {
        if s.storage_class == xcoff::C_FILE {
            return (sym::SXXX, "")
        }
        return (sym::SXXX, "unrecognised StorageClass for sectionNumber = -2")
    }
    if s.section_number == 0 {
        return (sym::SXXX, "")
    }
    let sect_type = f.sections[s.section_number - 1].section_header.type
    when sect_type is {
        xcoff::STYP_DWARF | xcoff::STYP_DEBUG => {
            return (sym::SXXX, "")
        }
        xcoff::STYP_DATA | xcoff::STYP_BSS | xcoff::STYP_TEXT => {
        }
        _ => {
            return (sym::SXXX, fmt::sprintf("getSymbolType for Section type 0x%x not implemented", sect_type))
        }
    }
    when s.storage_class is {
        xcoff::C_HIDEXT | xcoff::C_EXT | xcoff::C_WEAKEXT => {
            when s.aux_c_sect.storage_mapping_class is {
                xcoff::XMC_PR => {
                    if sect_type == xcoff::STYP_TEXT {
                        return (sym::STEXT, "")
                    }
                    return (sym::SXXX, fmt::sprintf("unrecognised Section Type 0x%x for Storage Class 0x%x with Storage Map XMC_PR", sect_type, s.storage_class))
                }
                xcoff::XMC_RW => {
                    if sect_type == xcoff::STYP_DATA {
                        return (sym::SDATA, "")
                    }
                    if sect_type == xcoff::STYP_BSS {
                        return (sym::SBSS, "")
                    }
                    return (sym::SXXX, fmt::sprintf("unrecognised Section Type 0x%x for Storage Class 0x%x with Storage Map XMC_RW", sect_type, s.storage_class))
                }
                xcoff::XMC_DS => {
                    if sect_type == xcoff::STYP_DATA {
                        return (sym::SDATA, "")
                    }
                    return (sym::SXXX, fmt::sprintf("unrecognised Section Type 0x%x for Storage Class 0x%x with Storage Map XMC_DS", sect_type, s.storage_class))
                }
                xcoff::XMC_TC0 | xcoff::XMC_TE => {
                    if sect_type == xcoff::STYP_DATA {
                        return (sym::SXCOFFTOC, "")
                    }
                    return (sym::SXXX, fmt::sprintf("unrecognised Section Type 0x%x for Storage Class 0x%x with Storage Map XMC_DS", sect_type, s.storage_class))
                }
                _ => {
                    return (sym::SXXX, fmt::sprintf("getSymbolType for Storage class 0x%x and Storage Map 0x%x not implemented", s.storage_class, s.aux_c_sect.storage_mapping_class))
                }
            }
        }
        _ => {
            return (sym::SXXX, fmt::sprintf("getSymbolType for Storage class 0x%x not implemented", s.storage_class))
        }
    }
}

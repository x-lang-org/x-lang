// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package xcoff implements access to XCOFF (Extended Common Object File Format) files.

// Translated from go1.27.5 src/internal/xcoff/file.go
module xcoff

import debug.dwarf
import encoding.binary
import errors
import fmt
import internal.saferio
import io
import os
import strings

// SectionHeader holds information about an XCOFF section header.
export struct SectionHeader {
    export name: string,
    export virtual_address: uint64,
    export size: uint64,
    export type: uint32,
    export relptr: uint64,
    export nreloc: uint32,
}

export struct Section {
    export section_header: SectionHeader,
    export relocs: [Reloc],
    export reader_at: io::ReaderAt,
    sr: &io::SectionReader,
}

export function (self_recv: Section).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.reader_at.read_at(p, off)
}

// AuxiliaryCSect holds information about an XCOFF symbol in an AUX_CSECT entry.
export struct AuxiliaryCSect {
    export length: int64,
    export storage_mapping_class: integer,
    export symbol_type: integer,
}

// AuxiliaryFcn holds information about an XCOFF symbol in an AUX_FCN entry.
export struct AuxiliaryFcn {
    export size: int64,
}

export struct Symbol {
    export name: string,
    export value: uint64,
    export section_number: integer,
    export storage_class: integer,
    export aux_fcn: AuxiliaryFcn,
    export aux_c_sect: AuxiliaryCSect,
}

export struct Reloc {
    export virtual_address: uint64,
    export symbol: &Symbol,
    export signed: boolean,
    export instruction_fixed: boolean,
    export length: uint8,
    export type: uint8,
}

// ImportedSymbol holds information about an imported XCOFF symbol.
export struct ImportedSymbol {
    export name: string,
    export library: string,
}

// FileHeader holds information about an XCOFF file header.
export struct FileHeader {
    export target_machine: uint16,
}

// A File represents an open XCOFF file.
export struct File {
    export file_header: FileHeader,
    export sections: [&Section],
    export symbols: [&Symbol],
    export string_table: [byte],
    export library_paths: [string],
    closer: io::Closer,
}

// open opens the named file using os.Open and prepares it for use as an XCOFF binary.
export function open(name: string) -> (&File, Error) {
    let (mutable f, mutable err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    let mutable ff: &File = nil
    (ff, err) = new_file(f)
    if err != nil {
        f.close()
        return (nil, err)
    }
    ff.closer = f
    return (ff, nil)
}

// File.close closes the File.
// If the File was created using NewFile directly instead of Open,
// Close has no effect.
export function (mutable f: &File).close() -> Error {
    let mutable err: Error = nil
    if f.closer != nil {
        err = f.closer.close()
        f.closer = nil
    }
    return err
}

// File.section returns the first section with the given name, or nil if no such
// section exists.
// Xcoff have section's name limited to 8 bytes. Some sections like .gosymtab
// can be trunked but this method will still find them.
export function (f: &File).section(name: string) -> &Section {
    for s in f.sections {
        if s.section_header.name == name or (name.length() > 8 and s.section_header.name == name[..<8]) {
            return s
        }
    }
    return nil
}

// File.section_by_type returns the first section in f with the
// given type, or nil if there is no such section.
export function (f: &File).section_by_type(typ: uint32) -> &Section {
    for s in f.sections {
        if s.section_header.type == typ {
            return s
        }
    }
    return nil
}

// cstring converts ASCII byte sequence b to string.
// It stops once it finds 0 or reaches end of b.
function cstring(b: [byte]) -> string {
    let mutable i: integer = 0
    {
        i = 0
        while i < b.length() and b[i] != 0 {
            i += 1
        }
    }
    return b[..<i] as string
}

// get_string extracts a string from an XCOFF string table.
function get_string(st: [byte], offset: uint32) -> (string, boolean) {
    if offset < 4 or offset as integer >= st.length() {
        return ("", false)
    }
    return (cstring(st[offset..]), true)
}

// new_file creates a new File for accessing an XCOFF binary in an underlying reader.
export function new_file(r: io::ReaderAt) -> (&File, Error) {
    let mutable sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let mutable magic: uint16 = 0
    {
        let err = binary::read(sr, binary::big_endian, &magic)
        if err != nil {
            return (nil, err)
        }
    }
    if magic != U802_TOCMAGIC and magic != U64_TOCMAGIC {
        return (nil, fmt::errorf("unrecognised XCOFF magic: 0x%x", magic))
    }
    let mutable f = &File {}
    f.file_header.target_machine = magic
    {
        let (_, err) = sr.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable nscns: uint16 = 0
    let mutable symptr: uint64 = 0
    let mutable nsyms: uint32 = 0
    let mutable opthdr: uint16 = 0
    let mutable hdrsz: integer = 0
    when f.file_header.target_machine is {
        U802_TOCMAGIC => {
            let fhdr = &FileHeader32 {}
            {
                let err = binary::read(sr, binary::big_endian, fhdr)
                if err != nil {
                    return (nil, err)
                }
            }
            nscns = fhdr.fnscns
            symptr = fhdr.fsymptr as uint64
            nsyms = fhdr.fnsyms
            opthdr = fhdr.fopthdr
            hdrsz = FILHSZ_32
        }
        U64_TOCMAGIC => {
            let fhdr = &FileHeader64 {}
            {
                let err = binary::read(sr, binary::big_endian, fhdr)
                if err != nil {
                    return (nil, err)
                }
            }
            nscns = fhdr.fnscns
            symptr = fhdr.fsymptr
            nsyms = fhdr.fnsyms
            opthdr = fhdr.fopthdr
            hdrsz = FILHSZ_64
        }
    }
    if symptr == 0 or nsyms <= 0 {
        return (nil, fmt::errorf("no symbol table"))
    }
    let offset = symptr + (nsyms as uint64) * SYMESZ
    {
        let (_, err) = sr.seek(offset as int64, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable l: uint32 = 0
    {
        let err = binary::read(sr, binary::big_endian, &l)
        if err != nil {
            return (nil, err)
        }
    }
    if l > 4 {
        let (st, err) = saferio::read_data_at(sr, l as uint64, offset as int64)
        if err != nil {
            return (nil, err)
        }
        f.string_table = st
    }
    {
        let (_, err) = sr.seek((hdrsz as int64) + (opthdr as int64), io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let c = saferio::slice_cap<&Section>(nscns as uint64)
    if c < 0 {
        return (nil, fmt::errorf("too many XCOFF sections (%d)", nscns))
    }
    f.sections = ([&Section])::with_capacity(c)
    {
        let mutable i = 0
        while i < nscns as integer {
            let mutable scnptr: uint64 = 0
            let mutable s = &Section {}
            when f.file_header.target_machine is {
                U802_TOCMAGIC => {
                    let shdr = &SectionHeader32 {}
                    {
                        let err = binary::read(sr, binary::big_endian, shdr)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    s.section_header.name = cstring(shdr.sname[..])
                    s.section_header.virtual_address = shdr.svaddr as uint64
                    s.section_header.size = shdr.ssize as uint64
                    scnptr = shdr.sscnptr as uint64
                    s.section_header.type = shdr.sflags
                    s.section_header.relptr = shdr.srelptr as uint64
                    s.section_header.nreloc = shdr.snreloc as uint32
                }
                U64_TOCMAGIC => {
                    let shdr = &SectionHeader64 {}
                    {
                        let err = binary::read(sr, binary::big_endian, shdr)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    s.section_header.name = cstring(shdr.sname[..])
                    s.section_header.virtual_address = shdr.svaddr
                    s.section_header.size = shdr.ssize
                    scnptr = shdr.sscnptr
                    s.section_header.type = shdr.sflags
                    s.section_header.relptr = shdr.srelptr
                    s.section_header.nreloc = shdr.snreloc
                }
            }
            let mutable r2 = r
            if scnptr == 0 {
                r2 = &NobitsSectionReader {}
            }
            s.sr = io::new_section_reader(r2, scnptr as int64, s.section_header.size as int64)
            s.reader_at = s.sr
            f.sections = f.sections.appending(s)
            i += 1
        }
    }
    let mutable idx_to_sym = ({integer: &Symbol})::new()
    {
        let (_, err) = sr.seek(symptr as int64, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    f.symbols = ([&Symbol])::with_length(0)
    {
        let mutable i = 0
        while i < nsyms as integer {
            let mutable numaux: integer = 0
            let mutable ok: boolean = false
            let mutable need_aux_fcn: boolean = false
            let mutable sym = &Symbol {}
            when f.file_header.target_machine is {
                U802_TOCMAGIC => {
                    let se = &SymEnt32 {}
                    {
                        let err = binary::read(sr, binary::big_endian, se)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    numaux = se.nnumaux as integer
                    sym.section_number = se.nscnum as integer
                    sym.storage_class = se.nsclass as integer
                    sym.value = se.nvalue as uint64
                    need_aux_fcn = se.ntype & SYM_TYPE_FUNC != 0 and numaux > 1
                    let zeroes = binary::big_endian.uint32(se.nname[..<4])
                    if zeroes != 0 {
                        sym.name = cstring(se.nname[..])
                    } else {
                        let offset = binary::big_endian.uint32(se.nname[4..])
                        (sym.name, ok) = get_string(f.string_table, offset)
                        if not ok {
                            jump 'skip
                        }
                    }
                }
                U64_TOCMAGIC => {
                    let se = &SymEnt64 {}
                    {
                        let err = binary::read(sr, binary::big_endian, se)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    numaux = se.nnumaux as integer
                    sym.section_number = se.nscnum as integer
                    sym.storage_class = se.nsclass as integer
                    sym.value = se.nvalue
                    need_aux_fcn = se.ntype & SYM_TYPE_FUNC != 0 and numaux > 1
                    (sym.name, ok) = get_string(f.string_table, se.noffset)
                    if not ok {
                        jump 'skip
                    }
                }
            }
            if sym.storage_class != C_EXT and sym.storage_class != C_WEAKEXT and sym.storage_class != C_HIDEXT {
                jump 'skip
            }
            if numaux < 1 or i + numaux >= nsyms as integer {
                jump 'skip
            }
            if sym.section_number > nscns as integer {
                jump 'skip
            }
            if sym.section_number == 0 {
                sym.value = 0
            } else {
                sym.value -= f.sections[sym.section_number - 1].section_header.virtual_address
            }
            idx_to_sym[i] = sym
            if need_aux_fcn {
                when f.file_header.target_machine is {
                    U802_TOCMAGIC => {
                        let aux = &AuxFcn32 {}
                        {
                            let err = binary::read(sr, binary::big_endian, aux)
                            if err != nil {
                                return (nil, err)
                            }
                        }
                        sym.aux_fcn.size = aux.xfsize as int64
                    }
                    U64_TOCMAGIC => {
                        let aux = &AuxFcn64 {}
                        {
                            let err = binary::read(sr, binary::big_endian, aux)
                            if err != nil {
                                return (nil, err)
                            }
                        }
                        sym.aux_fcn.size = aux.xfsize as int64
                    }
                }
            }
            if not need_aux_fcn {
                {
                    let (_, err) = sr.seek(((numaux - 1) as int64) * SYMESZ, io::SEEK_CURRENT)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
            i += numaux
            numaux = 0
            when f.file_header.target_machine is {
                U802_TOCMAGIC => {
                    let aux = &AuxCSect32 {}
                    {
                        let err = binary::read(sr, binary::big_endian, aux)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    sym.aux_c_sect.symbol_type = (aux.xsmtyp & 0x7) as integer
                    sym.aux_c_sect.storage_mapping_class = aux.xsmclas as integer
                    sym.aux_c_sect.length = aux.xscnlen as int64
                }
                U64_TOCMAGIC => {
                    let aux = &AuxCSect64 {}
                    {
                        let err = binary::read(sr, binary::big_endian, aux)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    sym.aux_c_sect.symbol_type = (aux.xsmtyp & 0x7) as integer
                    sym.aux_c_sect.storage_mapping_class = aux.xsmclas as integer
                    sym.aux_c_sect.length = ((aux.xscnlenhi as int64) << 32) | (aux.xscnlenlo as int64)
                }
            }
            f.symbols = f.symbols.appending(sym)
            label 'skip:
            i += numaux
            {
                let (_, err) = sr.seek((numaux as int64) * SYMESZ, io::SEEK_CURRENT)
                if err != nil {
                    return (nil, err)
                }
            }
            i += 1
        }
    }
    for (sect_num, sect) in f.sections {
        if sect.section_header.type != STYP_TEXT and sect.section_header.type != STYP_DATA {
            continue
        }
        if sect.section_header.relptr == 0 {
            continue
        }
        let c = saferio::slice_cap<Reloc>(sect.section_header.nreloc as uint64)
        if c < 0 {
            return (nil, fmt::errorf("too many relocs (%d) for section %d", sect.section_header.nreloc, sect_num))
        }
        sect.relocs = ([Reloc])::with_capacity(c)
        {
            let (_, err) = sr.seek(sect.section_header.relptr as int64, io::SEEK_START)
            if err != nil {
                return (nil, err)
            }
        }
        {
            let mutable i = 0 as uint32
            while i < sect.section_header.nreloc {
                let mutable reloc = Reloc {}
                when f.file_header.target_machine is {
                    U802_TOCMAGIC => {
                        let rel = &Reloc32 {}
                        {
                            let err = binary::read(sr, binary::big_endian, rel)
                            if err != nil {
                                return (nil, err)
                            }
                        }
                        reloc.virtual_address = rel.rvaddr as uint64
                        reloc.symbol = idx_to_sym[rel.rsymndx as integer]
                        reloc.type = rel.rtype
                        reloc.length = (rel.rsize & 0x3F) + 1
                        if rel.rsize & 0x80 != 0 {
                            reloc.signed = true
                        }
                        if rel.rsize & 0x40 != 0 {
                            reloc.instruction_fixed = true
                        }
                    }
                    U64_TOCMAGIC => {
                        let rel = &Reloc64 {}
                        {
                            let err = binary::read(sr, binary::big_endian, rel)
                            if err != nil {
                                return (nil, err)
                            }
                        }
                        reloc.virtual_address = rel.rvaddr
                        reloc.symbol = idx_to_sym[rel.rsymndx as integer]
                        reloc.type = rel.rtype
                        reloc.length = (rel.rsize & 0x3F) + 1
                        if rel.rsize & 0x80 != 0 {
                            reloc.signed = true
                        }
                        if rel.rsize & 0x40 != 0 {
                            reloc.instruction_fixed = true
                        }
                    }
                }
                sect.relocs = sect.relocs.appending(reloc)
                i += 1
            }
        }
    }
    return (f, nil)
}

struct NobitsSectionReader {}

export function (&NobitsSectionReader).read_at(p: [byte], off: int64) -> (integer, Error) {
    return (0, errors::new("unexpected read from section with uninitialized data"))
}

// Section.data reads and returns the contents of the XCOFF section s.
export function (mutable s: &Section).data() -> ([byte], Error) {
    let dat = ([byte])::with_length(s.sr.size())
    let (n, mutable err) = s.sr.read_at(dat, 0)
    if n == dat.length() {
        err = nil
    }
    return (dat[..<n], err)
}

// File.c_sect reads and returns the contents of a csect.
export function (f: &File).c_sect(name: string) -> [byte] {
    for sym in f.symbols {
        if sym.name == name and sym.aux_c_sect.symbol_type == XTY_SD {
            {
                let i = sym.section_number - 1
                if 0 <= i and i < f.sections.length() {
                    let mutable s = f.sections[i]
                    if sym.value + (sym.aux_c_sect.length as uint64) <= s.section_header.size {
                        let dat = ([byte])::with_length(sym.aux_c_sect.length)
                        let (_, err) = s.sr.read_at(dat, sym.value as int64)
                        if err != nil {
                            return nil
                        }
                        return dat
                    }
                }
            }
            break
        }
    }
    return nil
}

export function (mutable f: &File).dwarf() -> (&dwarf::Data, Error) {
    let subtypes = ([uint32; 5]) { SSUBTYP_DWABREV, SSUBTYP_DWINFO, SSUBTYP_DWLINE, SSUBTYP_DWRNGES, SSUBTYP_DWSTR }
    let mutable dat: [[byte]; subtypes.length()] = ([[byte]; 5])::zero()
    for (i, subtype) in subtypes {
        let mutable s = f.section_by_type(STYP_DWARF | subtype)
        if s != nil {
            let (b, err) = s.data()
            if err != nil and b.length() as uint64 < s.section_header.size {
                return (nil, err)
            }
            dat[i] = b
        }
    }
    let abbrev = dat[0]
    let info = dat[1]
    let line = dat[2]
    let ranges = dat[3]
    let str = dat[4]
    return dwarf::new(abbrev, nil, nil, info, line, nil, ranges, str)
}

// readImportID returns the import file IDs stored inside the .loader section.
// Library name pattern is either path/base/member or base/member
function (mutable f: &File).read_import_i_ds(mutable s: &Section) -> ([string], Error) {
    {
        let (_, err) = s.sr.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable istlen: uint32 = 0
    let mutable nimpid: uint32 = 0
    let mutable impoff: uint64 = 0
    when f.file_header.target_machine is {
        U802_TOCMAGIC => {
            let lhdr = &LoaderHeader32 {}
            {
                let err = binary::read(s.sr, binary::big_endian, lhdr)
                if err != nil {
                    return (nil, err)
                }
            }
            istlen = lhdr.listlen
            nimpid = lhdr.lnimpid
            impoff = lhdr.limpoff as uint64
        }
        U64_TOCMAGIC => {
            let lhdr = &LoaderHeader64 {}
            {
                let err = binary::read(s.sr, binary::big_endian, lhdr)
                if err != nil {
                    return (nil, err)
                }
            }
            istlen = lhdr.listlen
            nimpid = lhdr.lnimpid
            impoff = lhdr.limpoff
        }
    }
    {
        let (_, err) = s.sr.seek(impoff as int64, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let table = ([byte])::with_length(istlen)
    {
        let (_, err) = io::read_full(s.sr, table)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable offset = 0
    let libpath = cstring(table[offset..])
    f.library_paths = strings::split(libpath, ":")
    offset += libpath.length() + 3
    let mutable all = ([string])::with_length(0)
    {
        let mutable i = 1
        while i < nimpid as integer {
            let impidpath = cstring(table[offset..])
            offset += impidpath.length() + 1
            let impidbase = cstring(table[offset..])
            offset += impidbase.length() + 1
            let impidmem = cstring(table[offset..])
            offset += impidmem.length() + 1
            let mutable path: string = ""
            if impidpath.length() > 0 {
                path = impidpath + "/" + impidbase + "/" + impidmem
            } else {
                path = impidbase + "/" + impidmem
            }
            all = all.appending(path)
            i += 1
        }
    }
    return (all, nil)
}

// File.imported_symbols returns the names of all symbols
// referred to by the binary f that are expected to be
// satisfied by other libraries at dynamic load time.
// It does not return weak symbols.
export function (mutable f: &File).imported_symbols() -> ([ImportedSymbol], Error) {
    let mutable s = f.section_by_type(STYP_LOADER)
    if s == nil {
        return (nil, nil)
    }
    {
        let (_, err) = s.sr.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable stlen: uint32 = 0
    let mutable stoff: uint64 = 0
    let mutable nsyms: uint32 = 0
    let mutable symoff: uint64 = 0
    when f.file_header.target_machine is {
        U802_TOCMAGIC => {
            let lhdr = &LoaderHeader32 {}
            {
                let err = binary::read(s.sr, binary::big_endian, lhdr)
                if err != nil {
                    return (nil, err)
                }
            }
            stlen = lhdr.lstlen
            stoff = lhdr.lstoff as uint64
            nsyms = lhdr.lnsyms
            symoff = LDHDRSZ_32
        }
        U64_TOCMAGIC => {
            let lhdr = &LoaderHeader64 {}
            {
                let err = binary::read(s.sr, binary::big_endian, lhdr)
                if err != nil {
                    return (nil, err)
                }
            }
            stlen = lhdr.lstlen
            stoff = lhdr.lstoff
            nsyms = lhdr.lnsyms
            symoff = lhdr.lsymoff
        }
    }
    {
        let (_, err) = s.sr.seek(stoff as int64, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let st = ([byte])::with_length(stlen)
    {
        let (_, err) = io::read_full(s.sr, st)
        if err != nil {
            return (nil, err)
        }
    }
    let (libs, err) = f.read_import_i_ds(s)
    if err != nil {
        return (nil, err)
    }
    {
        let (_, err) = s.sr.seek(symoff as int64, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable all = ([ImportedSymbol])::with_length(0)
    {
        let mutable i = 0
        while i < nsyms as integer {
            let mutable name: string = ""
            let mutable ifile: uint32 = 0
            let mutable ok: boolean = false
            when f.file_header.target_machine is {
                U802_TOCMAGIC => {
                    let ldsym = &LoaderSymbol32 {}
                    {
                        let err = binary::read(s.sr, binary::big_endian, ldsym)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    if ldsym.lsmtype & 0x40 == 0 {
                        i += 1
                        continue
                    }
                    let zeroes = binary::big_endian.uint32(ldsym.lname[..<4])
                    if zeroes != 0 {
                        name = cstring(ldsym.lname[..])
                    } else {
                        let offset = binary::big_endian.uint32(ldsym.lname[4..])
                        (name, ok) = get_string(st, offset)
                        if not ok {
                            i += 1
                            continue
                        }
                    }
                    ifile = ldsym.lifile
                }
                U64_TOCMAGIC => {
                    let ldsym = &LoaderSymbol64 {}
                    {
                        let err = binary::read(s.sr, binary::big_endian, ldsym)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    if ldsym.lsmtype & 0x40 == 0 {
                        i += 1
                        continue
                    }
                    (name, ok) = get_string(st, ldsym.loffset)
                    if not ok {
                        i += 1
                        continue
                    }
                    ifile = ldsym.lifile
                }
            }
            let mutable sym = ImportedSymbol {}
            sym.name = name
            if ifile >= 1 and ifile as integer <= libs.length() {
                sym.library = libs[ifile - 1]
            }
            all = all.appending(sym)
            i += 1
        }
    }
    return (all, nil)
}

// File.imported_libraries returns the names of all libraries
// referred to by the binary f that are expected to be
// linked with the binary at dynamic link time.
export function (mutable f: &File).imported_libraries() -> ([string], Error) {
    let s = f.section_by_type(STYP_LOADER)
    if s == nil {
        return (nil, nil)
    }
    let (all, err) = f.read_import_i_ds(s)
    return (all, err)
}

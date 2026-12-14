// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package macho implements access to Mach-O object files.
// 
// # Security
// 
// This package is not designed to be hardened against adversarial inputs, and is
// outside the scope of https://go.dev/security/policy. In particular, only basic
// validation is done when parsing object files. As such, care should be taken when
// parsing untrusted inputs, as parsing malformed files may consume significant
// resources, or cause panics.
// 

// Translated from go1.27.5 src/debug/macho/file.go
module macho

import bytes
import compress.zlib
import debug.dwarf
import encoding.binary
import fmt
import internal.saferio
import io
import os
import strings

// A File represents an open Mach-O file.
export struct File {
    export file_header: FileHeader,
    export byte_order: binary::ByteOrder,
    export loads: [Load],
    export sections: [&Section],
    export symtab: &Symtab,
    export dysymtab: &Dysymtab,
    closer: io::Closer,
}

// A Load represents any Mach-O load command.
export interface Load {
    function raw() -> [byte]
}

// A LoadBytes is the uninterpreted bytes of a Mach-O load command.
export type LoadBytes = [byte]

export function (b: LoadBytes).raw() -> [byte] {
    return b
}

// A SegmentHeader is the header for a Mach-O 32-bit or 64-bit load segment command.
export struct SegmentHeader {
    export cmd: LoadCmd,
    export len: uint32,
    export name: string,
    export addr: uint64,
    export memsz: uint64,
    export offset: uint64,
    export filesz: uint64,
    export maxprot: uint32,
    export prot: uint32,
    export nsect: uint32,
    export flag: uint32,
}

// A Segment represents a Mach-O 32-bit or 64-bit load segment command.
export struct Segment {
    export load_bytes: LoadBytes,
    export segment_header: SegmentHeader,
    export reader_at: io::ReaderAt,
    sr: &io::SectionReader,
}

export function (self_recv: Segment).raw() -> [byte] {
    return self_recv.load_bytes.raw()
}

export function (self_recv: Segment).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.reader_at.read_at(p, off)
}

// Segment.data reads and returns the contents of the segment.
export function (s: &Segment).data() -> ([byte], Error) {
    return saferio::read_data_at(s.sr, s.segment_header.filesz, 0)
}

// Segment.open returns a new ReadSeeker reading the segment.
export function (s: &Segment).open() -> io::ReadSeeker {
    return io::new_section_reader(s.sr, 0, (1 << 63) - 1)
}

export struct SectionHeader {
    export name: string,
    export seg: string,
    export addr: uint64,
    export size: uint64,
    export offset: uint32,
    export align: uint32,
    export reloff: uint32,
    export nreloc: uint32,
    export flags: uint32,
}

// A Reloc represents a Mach-O relocation.
export struct Reloc {
    export addr: uint32,
    export value: uint32,
    export type: uint8,
    export len: uint8,
    export pcrel: boolean,
    export extern: boolean,
    export scattered: boolean,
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

// Section.data reads and returns the contents of the Mach-O section.
export function (s: &Section).data() -> ([byte], Error) {
    return saferio::read_data_at(s.sr, s.section_header.size, 0)
}

// Section.open returns a new ReadSeeker reading the Mach-O section.
export function (s: &Section).open() -> io::ReadSeeker {
    return io::new_section_reader(s.sr, 0, (1 << 63) - 1)
}

// A Dylib represents a Mach-O load dynamic library command.
export struct Dylib {
    export load_bytes: LoadBytes,
    export name: string,
    export time: uint32,
    export current_version: uint32,
    export compat_version: uint32,
}

export function (self_recv: Dylib).raw() -> [byte] {
    return self_recv.load_bytes.raw()
}

// A Symtab represents a Mach-O symbol table command.
export struct Symtab {
    export load_bytes: LoadBytes,
    export symtab_cmd: SymtabCmd,
    export syms: [Symbol],
}

export function (self_recv: Symtab).raw() -> [byte] {
    return self_recv.load_bytes.raw()
}

// A Dysymtab represents a Mach-O dynamic symbol table command.
export struct Dysymtab {
    export load_bytes: LoadBytes,
    export dysymtab_cmd: DysymtabCmd,
    export indirect_syms: [uint32],
}

export function (self_recv: Dysymtab).raw() -> [byte] {
    return self_recv.load_bytes.raw()
}

// A Rpath represents a Mach-O rpath command.
export struct Rpath {
    export load_bytes: LoadBytes,
    export path: string,
}

export function (self_recv: Rpath).raw() -> [byte] {
    return self_recv.load_bytes.raw()
}

// A Symbol is a Mach-O 32-bit or 64-bit symbol table entry.
export struct Symbol {
    export name: string,
    export type: uint8,
    export sect: uint8,
    export desc: uint16,
    export value: uint64,
}

// FormatError is returned by some operations if the data does
// not have the correct format for an object file.
export struct FormatError {
    off: int64,
    msg: string,
    val: any,
}

export function (e: &FormatError).error() -> string {
    let mutable msg = e.msg
    if e.val != nil {
        msg += fmt::sprintf(" '%v'", e.val)
    }
    msg += fmt::sprintf(" in record at byte %#x", e.off)
    return msg
}

// open opens the named file using `os::open` and prepares it for use as a Mach-O binary.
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

// File.close closes the `File`.
// If the `File` was created using `new_file` directly instead of `open`,
// Close has no effect.
export function (mutable f: &File).close() -> Error {
    let mutable err: Error = nil
    if f.closer != nil {
        err = f.closer.close()
        f.closer = nil
    }
    return err
}

// new_file creates a new `File` for accessing a Mach-O binary in an underlying reader.
// The Mach-O binary is expected to start at position 0 in the ReaderAt.
export function new_file(r: io::ReaderAt) -> (&File, Error) {
    let mutable f = &File {}
    let sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let ident: [byte; 4] = ([byte; 4])::zero()
    {
        let (_, err) = r.read_at(ident[0..], 0)
        if err != nil {
            return (nil, err)
        }
    }
    let be = binary::big_endian.uint32(ident[0..])
    let le = binary::little_endian.uint32(ident[0..])
    when MAGIC32 & ~(1 as uint32) is {
        be & ~(1 as uint32) => {
            f.byte_order = binary::big_endian
            f.file_header.magic = be
        }
        le & ~(1 as uint32) => {
            f.byte_order = binary::little_endian
            f.file_header.magic = le
        }
        _ => {
            return (nil, &FormatError { off: 0, msg: "invalid magic number", val: nil })
        }
    }
    {
        let err = binary::read(sr, f.byte_order, &f.file_header)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable offset = FILE_HEADER_SIZE32 as int64
    if f.file_header.magic == MAGIC64 {
        offset = FILE_HEADER_SIZE64
    }
    let (mutable dat, err) = saferio::read_data_at(r, f.file_header.cmdsz as uint64, offset)
    if err != nil {
        return (nil, err)
    }
    let c = saferio::slice_cap<Load>(f.file_header.ncmd as uint64)
    if c < 0 {
        return (nil, &FormatError { off: offset, msg: "too many load commands", val: nil })
    }
    f.loads = ([Load])::with_capacity(c)
    let bo = f.byte_order
    {
        let mutable i = 0 as uint32
        while i < f.file_header.ncmd {
            if dat.length() < 8 {
                return (nil, &FormatError { off: offset, msg: "command block too small", val: nil })
            }
            let cmd = bo.uint32(dat[0..<4]) as LoadCmd
            let siz = bo.uint32(dat[4..<8])
            if siz < 8 or siz > dat.length() as uint32 {
                return (nil, &FormatError { off: offset, msg: "invalid command block size", val: nil })
            }
            let mutable cmddat: [byte] = nil
            (cmddat, dat) = (dat[0..<siz], dat[siz..])
            offset += siz as int64
            let mutable s: &Segment = nil
            when cmd is {
                LOAD_CMD_RPATH => {
                    let mutable hdr = RpathCmd {}
                    let b = bytes::new_reader(cmddat)
                    {
                        let err = binary::read(b, bo, &hdr)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    let mutable l = &Rpath {}
                    if hdr.path >= cmddat.length() as uint32 {
                        return (nil, &FormatError { off: offset, msg: "invalid path in rpath command", val: hdr.path })
                    }
                    l.path = cstring(cmddat[hdr.path..])
                    l.load_bytes = cmddat as LoadBytes
                    f.loads = f.loads.appending(l)
                }
                LOAD_CMD_DYLIB => {
                    let mutable hdr = DylibCmd {}
                    let b = bytes::new_reader(cmddat)
                    {
                        let err = binary::read(b, bo, &hdr)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    let mutable l = &Dylib {}
                    if hdr.name >= cmddat.length() as uint32 {
                        return (nil, &FormatError { off: offset, msg: "invalid name in dynamic library command", val: hdr.name })
                    }
                    l.name = cstring(cmddat[hdr.name..])
                    l.time = hdr.time
                    l.current_version = hdr.current_version
                    l.compat_version = hdr.compat_version
                    l.load_bytes = cmddat as LoadBytes
                    f.loads = f.loads.appending(l)
                }
                LOAD_CMD_SYMTAB => {
                    let mutable hdr = SymtabCmd {}
                    let b = bytes::new_reader(cmddat)
                    {
                        let err = binary::read(b, bo, &hdr)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    let (strtab, mutable err) = saferio::read_data_at(r, hdr.strsize as uint64, hdr.stroff as int64)
                    if err != nil {
                        return (nil, err)
                    }
                    let mutable symsz: integer = 0
                    if f.file_header.magic == MAGIC64 {
                        symsz = 16
                    } else {
                        symsz = 12
                    }
                    let mutable symdat: [byte] = nil
                    (symdat, err) = saferio::read_data_at(r, (hdr.nsyms as uint64) * (symsz as uint64), hdr.symoff as int64)
                    if err != nil {
                        return (nil, err)
                    }
                    let mutable st: &Symtab = nil
                    (st, err) = f.parse_symtab(symdat, strtab, cmddat, &hdr, offset)
                    if err != nil {
                        return (nil, err)
                    }
                    f.loads = f.loads.appending(st)
                    f.symtab = st
                }
                LOAD_CMD_DYSYMTAB => {
                    let mutable hdr = DysymtabCmd {}
                    let b = bytes::new_reader(cmddat)
                    {
                        let err = binary::read(b, bo, &hdr)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    if f.symtab == nil {
                        return (nil, &FormatError { off: offset, msg: "dynamic symbol table seen before any ordinary symbol table", val: nil })
                    } else if hdr.iundefsym > f.symtab.syms.length() as uint32 {
                        return (nil, &FormatError { off: offset, msg: fmt::sprintf("undefined symbols index in dynamic symbol table command is greater than symbol table length (%d > %d)", hdr.iundefsym, f.symtab.syms.length()), val: nil })
                    } else if hdr.iundefsym + hdr.nundefsym > f.symtab.syms.length() as uint32 {
                        return (nil, &FormatError { off: offset, msg: fmt::sprintf("number of undefined symbols after index in dynamic symbol table command is greater than symbol table length (%d > %d)", hdr.iundefsym + hdr.nundefsym, f.symtab.syms.length()), val: nil })
                    }
                    let (dat, err) = saferio::read_data_at(r, (hdr.nindirectsyms as uint64) * 4, hdr.indirectsymoff as int64)
                    if err != nil {
                        return (nil, err)
                    }
                    let x = ([uint32])::with_length(hdr.nindirectsyms)
                    {
                        let err = binary::read(bytes::new_reader(dat), bo, x)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    let mutable st = &Dysymtab {}
                    st.load_bytes = cmddat as LoadBytes
                    st.dysymtab_cmd = hdr
                    st.indirect_syms = x
                    f.loads = f.loads.appending(st)
                    f.dysymtab = st
                }
                LOAD_CMD_SEGMENT => {
                    let mutable seg32 = Segment32 {}
                    let b = bytes::new_reader(cmddat)
                    {
                        let err = binary::read(b, bo, &seg32)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    s = &Segment {}
                    s.load_bytes = cmddat
                    s.segment_header.cmd = cmd
                    s.segment_header.len = siz
                    s.segment_header.name = cstring(seg32.name[0..])
                    s.segment_header.addr = seg32.addr as uint64
                    s.segment_header.memsz = seg32.memsz as uint64
                    s.segment_header.offset = seg32.offset as uint64
                    s.segment_header.filesz = seg32.filesz as uint64
                    s.segment_header.maxprot = seg32.maxprot
                    s.segment_header.prot = seg32.prot
                    s.segment_header.nsect = seg32.nsect
                    s.segment_header.flag = seg32.flag
                    f.loads = f.loads.appending(s)
                    {
                        let mutable i = 0
                        while i < s.segment_header.nsect as integer {
                            let mutable sh32 = Section32 {}
                            {
                                let err = binary::read(b, bo, &sh32)
                                if err != nil {
                                    return (nil, err)
                                }
                            }
                            let mutable sh = &Section {}
                            sh.section_header.name = cstring(sh32.name[0..])
                            sh.section_header.seg = cstring(sh32.seg[0..])
                            sh.section_header.addr = sh32.addr as uint64
                            sh.section_header.size = sh32.size as uint64
                            sh.section_header.offset = sh32.offset
                            sh.section_header.align = sh32.align
                            sh.section_header.reloff = sh32.reloff
                            sh.section_header.nreloc = sh32.nreloc
                            sh.section_header.flags = sh32.flags
                            {
                                let err = f.push_section(sh, r)
                                if err != nil {
                                    return (nil, err)
                                }
                            }
                            i += 1
                        }
                    }
                }
                LOAD_CMD_SEGMENT64 => {
                    let mutable seg64 = Segment64 {}
                    let b = bytes::new_reader(cmddat)
                    {
                        let err = binary::read(b, bo, &seg64)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    s = &Segment {}
                    s.load_bytes = cmddat
                    s.segment_header.cmd = cmd
                    s.segment_header.len = siz
                    s.segment_header.name = cstring(seg64.name[0..])
                    s.segment_header.addr = seg64.addr
                    s.segment_header.memsz = seg64.memsz
                    s.segment_header.offset = seg64.offset
                    s.segment_header.filesz = seg64.filesz
                    s.segment_header.maxprot = seg64.maxprot
                    s.segment_header.prot = seg64.prot
                    s.segment_header.nsect = seg64.nsect
                    s.segment_header.flag = seg64.flag
                    f.loads = f.loads.appending(s)
                    {
                        let mutable i = 0
                        while i < s.segment_header.nsect as integer {
                            let mutable sh64 = Section64 {}
                            {
                                let err = binary::read(b, bo, &sh64)
                                if err != nil {
                                    return (nil, err)
                                }
                            }
                            let mutable sh = &Section {}
                            sh.section_header.name = cstring(sh64.name[0..])
                            sh.section_header.seg = cstring(sh64.seg[0..])
                            sh.section_header.addr = sh64.addr
                            sh.section_header.size = sh64.size
                            sh.section_header.offset = sh64.offset
                            sh.section_header.align = sh64.align
                            sh.section_header.reloff = sh64.reloff
                            sh.section_header.nreloc = sh64.nreloc
                            sh.section_header.flags = sh64.flags
                            {
                                let err = f.push_section(sh, r)
                                if err != nil {
                                    return (nil, err)
                                }
                            }
                            i += 1
                        }
                    }
                }
                _ => {
                    f.loads = f.loads.appending(cmddat as LoadBytes)
                }
            }
            if s != nil {
                if s.segment_header.offset as int64 < 0 {
                    return (nil, &FormatError { off: offset, msg: "invalid section offset", val: s.segment_header.offset })
                }
                if s.segment_header.filesz as int64 < 0 {
                    return (nil, &FormatError { off: offset, msg: "invalid section file size", val: s.segment_header.filesz })
                }
                s.sr = io::new_section_reader(r, s.segment_header.offset as int64, s.segment_header.filesz as int64)
                s.reader_at = s.sr
            }
            i += 1
        }
    }
    return (f, nil)
}

function (f: &File).parse_symtab(symdat: [byte], strtab: [byte], cmddat: [byte], hdr: &SymtabCmd, offset: int64) -> (&Symtab, Error) {
    let bo = f.byte_order
    let c = saferio::slice_cap<Symbol>(hdr.nsyms as uint64)
    if c < 0 {
        return (nil, &FormatError { off: offset, msg: "too many symbols", val: nil })
    }
    let mutable symtab = ([Symbol])::with_capacity(c)
    let b = bytes::new_reader(symdat)
    {
        let mutable i = 0
        while i < hdr.nsyms as integer {
            let mutable n = Nlist64 {}
            if f.file_header.magic == MAGIC64 {
                {
                    let err = binary::read(b, bo, &n)
                    if err != nil {
                        return (nil, err)
                    }
                }
            } else {
                let mutable n32 = Nlist32 {}
                {
                    let err = binary::read(b, bo, &n32)
                    if err != nil {
                        return (nil, err)
                    }
                }
                n.name = n32.name
                n.type = n32.type
                n.sect = n32.sect
                n.desc = n32.desc
                n.value = n32.value as uint64
            }
            if n.name >= strtab.length() as uint32 {
                return (nil, &FormatError { off: offset, msg: "invalid name in symbol table", val: n.name })
            }
            let mutable name = cstring(strtab[n.name..])
            if strings::contains(name, ".") and name[0] == '_' {
                name = name[1..]
            }
            symtab = symtab.appending(Symbol { name: name, type: n.type, sect: n.sect, desc: n.desc, value: n.value })
            i += 1
        }
    }
    let mutable st = &Symtab {}
    st.load_bytes = cmddat as LoadBytes
    st.syms = symtab
    return (st, nil)
}

struct RelocInfo {
    export addr: uint32,
    export symnum: uint32,
}

function (mutable f: &File).push_section(mutable sh: &Section, r: io::ReaderAt) -> Error {
    f.sections = f.sections.appending(sh)
    sh.sr = io::new_section_reader(r, sh.section_header.offset as int64, sh.section_header.size as int64)
    sh.reader_at = sh.sr
    if sh.section_header.nreloc > 0 {
        let (reldat, err) = saferio::read_data_at(r, (sh.section_header.nreloc as uint64) * 8, sh.section_header.reloff as int64)
        if err != nil {
            return err
        }
        let b = bytes::new_reader(reldat)
        let bo = f.byte_order
        sh.relocs = ([Reloc])::with_length(sh.section_header.nreloc)
        for i in 0..<sh.relocs.length() {
            let mutable rel = &sh.relocs[i]
            let mutable ri = RelocInfo {}
            {
                let err = binary::read(b, bo, &ri)
                if err != nil {
                    return err
                }
            }
            if ri.addr & (1 << 31) != 0 {
                rel.addr = ri.addr & ((1 << 24) - 1)
                rel.type = ((ri.addr >> 24) & ((1 << 4) - 1)) as uint8
                rel.len = ((ri.addr >> 28) & ((1 << 2) - 1)) as uint8
                rel.pcrel = ri.addr & (1 << 30) != 0
                rel.value = ri.symnum
                rel.scattered = true
            } else {
                when bo is {
                    binary::little_endian => {
                        rel.addr = ri.addr
                        rel.value = ri.symnum & ((1 << 24) - 1)
                        rel.pcrel = ri.symnum & (1 << 24) != 0
                        rel.len = ((ri.symnum >> 25) & ((1 << 2) - 1)) as uint8
                        rel.extern = ri.symnum & (1 << 27) != 0
                        rel.type = ((ri.symnum >> 28) & ((1 << 4) - 1)) as uint8
                    }
                    binary::big_endian => {
                        rel.addr = ri.addr
                        rel.value = ri.symnum >> 8
                        rel.pcrel = ri.symnum & (1 << 7) != 0
                        rel.len = ((ri.symnum >> 5) & ((1 << 2) - 1)) as uint8
                        rel.extern = ri.symnum & (1 << 4) != 0
                        rel.type = (ri.symnum & ((1 << 4) - 1)) as uint8
                    }
                    _ => {
                        panic("unreachable")
                    }
                }
            }
        }
    }
    return nil
}

function cstring(b: [byte]) -> string {
    let mutable i = bytes::index_byte(b, 0)
    if i == -1 {
        i = b.length()
    }
    return b[0..<i] as string
}

// File.segment returns the first Segment with the given name, or nil if no such segment exists.
export function (f: &File).segment(name: string) -> &Segment {
    for l in f.loads {
        {
            let (s, ok) = try_as<&Segment>(l)
            if ok and s.segment_header.name == name {
                return s
            }
        }
    }
    return nil
}

// File.section returns the first section with the given name, or nil if no such
// section exists.
export function (f: &File).section(name: string) -> &Section {
    for s in f.sections {
        if s.section_header.name == name {
            return s
        }
    }
    return nil
}

// File.dwarf returns the DWARF debug information for the Mach-O file.
export function (f: &File).dwarf() -> (&dwarf::Data, Error) {
    let dwarf_suffix = function(s: &Section) -> string {
        let mutable sectname = s.section_header.name
        let mutable pfx: integer = 0
        when {
            strings::has_prefix(sectname, "__debug_") => {
                pfx = 8
            }
            strings::has_prefix(sectname, "__zdebug_") => {
                pfx = 9
            }
            _ => {
                return ""
            }
        }
        for longname in [
            "__debug_str_offsets", "__zdebug_line_str", "__zdebug_loclists", "__zdebug_pubnames",
            "__zdebug_pubtypes", "__zdebug_rnglists", "__zdebug_str_offsets"
        ] {
            if sectname == longname[..<16] {
                sectname = longname
                break
            }
        }
        return sectname[pfx..]
    }
    let section_data = function(mutable s: &Section) -> ([byte], Error) {
        let (mutable b, err) = s.data()
        if err != nil and b.length() as uint64 < s.section_header.size {
            return (nil, err)
        }
        if b.length() >= 12 and b[..<4] as string == "ZLIB" {
            let dlen = binary::big_endian.uint64(b[4..<12])
            let (r, mutable err) = zlib::new_reader(bytes::new_buffer(b[12..]))
            if err != nil {
                return (nil, err)
            }
            let mutable dbuf: [byte] = nil
            (dbuf, err) = saferio::read_data(r, dlen)
            if err != nil {
                return (nil, err)
            }
            {
                let err = r.close()
                if err != nil {
                    return (nil, err)
                }
            }
            b = dbuf
        }
        return (b, nil)
    }
    let mutable dat = { "abbrev": nil, "info": nil, "str": nil, "line": nil, "ranges": nil }
    for s in f.sections {
        let suffix = dwarf_suffix(s)
        if suffix == "" {
            continue
        }
        {
            let (_, ok) = dat[suffix]
            if not ok {
                continue
            }
        }
        let (b, err) = section_data(s)
        if err != nil {
            return (nil, err)
        }
        dat[suffix] = b
    }
    let (mutable d, err) = dwarf::new(dat["abbrev"], nil, nil, dat["info"], dat["line"], nil, dat["ranges"], dat["str"])
    if err != nil {
        return (nil, err)
    }
    for (i, s) in f.sections {
        let suffix = dwarf_suffix(s)
        if suffix == "" {
            continue
        }
        {
            let (_, ok) = dat[suffix]
            if ok {
                continue
            }
        }
        let (b, mutable err) = section_data(s)
        if err != nil {
            return (nil, err)
        }
        if suffix == "types" {
            err = d.add_types(fmt::sprintf("types-%d", i), b)
        } else {
            err = d.add_section(".debug_" + suffix, b)
        }
        if err != nil {
            return (nil, err)
        }
    }
    return (d, nil)
}

// File.imported_symbols returns the names of all symbols
// referred to by the binary f that are expected to be
// satisfied by other libraries at dynamic load time.
export function (f: &File).imported_symbols() -> ([string], Error) {
    if f.symtab == nil {
        return (nil, &FormatError { off: 0, msg: "missing symbol table", val: nil })
    }
    let st = f.symtab
    let dt = f.dysymtab
    let mutable all: [string] = nil
    if dt != nil {
        for s in st.syms[dt.dysymtab_cmd.iundefsym..<dt.dysymtab_cmd.iundefsym + dt.dysymtab_cmd.nundefsym] {
            all = all.appending(s.name)
        }
    } else {
        const N_TYPE = 0x0e
        const N_UNDF = 0x0
        const N_EXT = 0x01
        for s in st.syms {
            if s.type & N_TYPE == N_UNDF and s.type & N_EXT != 0 {
                all = all.appending(s.name)
            }
        }
    }
    return (all, nil)
}

// File.imported_libraries returns the paths of all libraries
// referred to by the binary f that are expected to be
// linked with the binary at dynamic link time.
export function (f: &File).imported_libraries() -> ([string], Error) {
    let mutable all: [string] = nil
    for l in f.loads {
        {
            let (lib, ok) = try_as<&Dylib>(l)
            if ok {
                all = all.appending(lib.name)
            }
        }
    }
    return (all, nil)
}

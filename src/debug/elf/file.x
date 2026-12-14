// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package elf implements access to ELF object files.
// 
// # Security
// 
// This package is not designed to be hardened against adversarial inputs, and is
// outside the scope of https://go.dev/security/policy. In particular, only basic
// validation is done when parsing object files. As such, care should be taken when
// parsing untrusted inputs, as parsing malformed files may consume significant
// resources, or cause panics.
// 

// Translated from go1.27.5 src/debug/elf/file.go
module elf

import bytes
import compress.zlib
import debug.dwarf
import encoding.binary
import errors
import fmt
import internal.saferio
import internal.zstd
import io
import math
import os
import strings
import unsafe

// A FileHeader represents an ELF file header.
export struct FileHeader {
    export class: Class,
    export data: Data,
    export version: Version,
    export osabi: OSABI,
    export abi_version: uint8,
    export byte_order: binary::ByteOrder,
    export type: Type,
    export machine: Machine,
    export entry: uint64,
}

// A File represents an open ELF file.
export struct File {
    export file_header: FileHeader,
    export sections: [&Section],
    export progs: [&Prog],
    closer: io::Closer,
    dyn_vers: [DynamicVersion],
    dyn_ver_needs: [DynamicVersionNeed],
    gnu_versym: [byte],
}

// A SectionHeader represents a single ELF section header.
export struct SectionHeader {
    export name: string,
    export type: SectionType,
    export flags: SectionFlag,
    export addr: uint64,
    export offset: uint64,
    export size: uint64,
    export link: uint32,
    export info: uint32,
    export addralign: uint64,
    export entsize: uint64,
    export file_size: uint64,
}

// A Section represents a single section in an ELF file.
export struct Section {
    export section_header: SectionHeader,
    export reader_at: io::ReaderAt,
    sr: &io::SectionReader,
    compression_type: CompressionType,
    compression_offset: int64,
}

export function (self_recv: Section).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.reader_at.read_at(p, off)
}

// Section.data reads and returns the contents of the ELF section.
// Even if the section is stored compressed in the ELF file,
// Data returns uncompressed data.
// For an `SHT_NOBITS` section, Data always returns a non-nil error.
export function (mutable s: &Section).data() -> ([byte], Error) {
    return saferio::read_data(s.open(), s.section_header.size)
}

// File.string_table reads and returns the string table given by the
// specified link value.
function (mutable f: &File).string_table(link: uint32) -> ([byte], Error) {
    if link <= 0 or link >= f.sections.length() as uint32 {
        return (nil, errors::new("section has invalid string table link"))
    }
    return f.sections[link].data()
}

// Section.open returns a new ReadSeeker reading the ELF section.
// Even if the section is stored compressed in the ELF file,
// the ReadSeeker reads uncompressed data.
// For an `SHT_NOBITS` section, all calls to the opened reader
// will return a non-nil error.
export function (mutable s: &Section).open() -> io::ReadSeeker {
    if s.section_header.type == SHT_NOBITS {
        return io::new_section_reader(&NobitsSectionReader {}, 0, s.section_header.size as int64)
    }
    let mutable zrd: (io::Reader) -> (io::ReadCloser, Error) = nil
    if s.section_header.flags & SHF_COMPRESSED == 0 {
        if not strings::has_prefix(s.section_header.name, ".zdebug") {
            return io::new_section_reader(s.sr, 0, (1 << 63) - 1)
        }
        let b = ([byte])::with_length(12)
        let (n, _) = s.sr.read_at(b, 0)
        if n != 12 or b[..<4] as string != "ZLIB" {
            return io::new_section_reader(s.sr, 0, (1 << 63) - 1)
        }
        s.compression_offset = 12
        s.compression_type = COMPRESS_ZLIB
        s.section_header.size = binary::big_endian.uint64(b[4..<12])
        zrd = zlib::new_reader
    } else if s.section_header.flags & SHF_ALLOC != 0 {
        return ErrorReader { error: &FormatError { off: s.section_header.offset as int64, msg: "SHF_COMPRESSED applies only to non-allocable sections", val: s.compression_type } }
    }
    when s.compression_type is {
        COMPRESS_ZLIB => {
            zrd = zlib::new_reader
        }
        COMPRESS_ZSTD => {
            zrd = function(r: io::Reader) -> (io::ReadCloser, Error) {
                return (io::nop_closer(zstd::new_reader(r)), nil)
            }
        }
    }
    if zrd == nil {
        return ErrorReader { error: &FormatError { off: s.section_header.offset as int64, msg: "unknown compression type", val: s.compression_type } }
    }
    return &ReadSeekerFromReader { reset: function() -> (io::Reader, Error) {
        let fr = io::new_section_reader(s.sr, s.compression_offset, (s.section_header.file_size as int64) - s.compression_offset)
        return zrd(fr)
    }, size: s.section_header.size as int64 }
}

// A ProgHeader represents a single ELF program header.
export struct ProgHeader {
    export type: ProgType,
    export flags: ProgFlag,
    export off: uint64,
    export vaddr: uint64,
    export paddr: uint64,
    export filesz: uint64,
    export memsz: uint64,
    export align: uint64,
}

// A Prog represents a single ELF program header in an ELF binary.
export struct Prog {
    export prog_header: ProgHeader,
    export reader_at: io::ReaderAt,
    sr: &io::SectionReader,
}

export function (self_recv: Prog).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.reader_at.read_at(p, off)
}

// Prog.open returns a new ReadSeeker reading the ELF program body.
export function (p: &Prog).open() -> io::ReadSeeker {
    return io::new_section_reader(p.sr, 0, (1 << 63) - 1)
}

// A Symbol represents an entry in an ELF symbol table section.
export struct Symbol {
    export name: string,
    export info: byte,
    export other: byte,
    export has_version: boolean,
    export version_index: VersionIndex,
    export section: SectionIndex,
    export value: uint64,
    export size: uint64,
    export version: string,
    export library: string,
}

export struct FormatError {
    off: int64,
    msg: string,
    val: any,
}

export function (e: &FormatError).error() -> string {
    let mutable msg = e.msg
    if e.val != nil {
        msg += fmt::sprintf(" '%v' ", e.val)
    }
    msg += fmt::sprintf("in record at byte %#x", e.off)
    return msg
}

// open opens the named file using `os::open` and prepares it for use as an ELF binary.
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

// File.section_by_type returns the first section in f with the
// given type, or nil if there is no such section.
export function (f: &File).section_by_type(typ: SectionType) -> &Section {
    for s in f.sections {
        if s.section_header.type == typ {
            return s
        }
    }
    return nil
}

// new_file creates a new `File` for accessing an ELF binary in an underlying reader.
// The ELF binary is expected to start at position 0 in the ReaderAt.
export function new_file(r: io::ReaderAt) -> (&File, Error) {
    let mutable sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let ident: [uint8; 16] = ([byte; 16])::zero()
    {
        let (_, err) = r.read_at(ident[0..], 0)
        if err != nil {
            return (nil, &FormatError { off: 0, msg: "cannot read ELF identifier", val: err })
        }
    }
    if ident[0] != '\x7f' or ident[1] != 'E' or ident[2] != 'L' or ident[3] != 'F' {
        return (nil, &FormatError { off: 0, msg: "bad magic number", val: ident[0..<4] })
    }
    let mutable f = &File {}
    f.file_header.class = ident[EI_CLASS] as Class
    when f.file_header.class is {
        ELFCLASS32 => {
        }
        ELFCLASS64 => {
        }
        _ => {
            return (nil, &FormatError { off: 0, msg: "unknown ELF class", val: f.file_header.class })
        }
    }
    f.file_header.data = ident[EI_DATA] as Data
    let mutable bo: binary::ByteOrder = nil
    when f.file_header.data is {
        ELFDATA2_LSB => {
            bo = binary::little_endian
        }
        ELFDATA2_MSB => {
            bo = binary::big_endian
        }
        _ => {
            return (nil, &FormatError { off: 0, msg: "unknown ELF data encoding", val: f.file_header.data })
        }
    }
    f.file_header.byte_order = bo
    f.file_header.version = ident[EI_VERSION] as Version
    if f.file_header.version != EV_CURRENT {
        return (nil, &FormatError { off: 0, msg: "unknown ELF version", val: f.file_header.version })
    }
    f.file_header.osabi = ident[EI_OSABI] as OSABI
    f.file_header.abi_version = ident[EI_ABIVERSION]
    let mutable phoff: int64 = 0
    let mutable phentsize: integer = 0
    let mutable phnum: integer = 0
    let mutable shoff: int64 = 0
    let mutable shentsize: integer = 0
    let mutable shnum: integer = 0
    let mutable shstrndx: integer = 0
    when f.file_header.class is {
        ELFCLASS32 => {
            let hdr = Header32 {}
            let data = ([byte])::with_length(unsafe::sizeof(hdr))
            {
                let (_, err) = sr.read_at(data, 0)
                if err != nil {
                    return (nil, err)
                }
            }
            f.file_header.type = bo.uint16(data[unsafe::offsetof(hdr.type)..]) as Type
            f.file_header.machine = bo.uint16(data[unsafe::offsetof(hdr.machine)..]) as Machine
            f.file_header.entry = bo.uint32(data[unsafe::offsetof(hdr.entry)..]) as uint64
            {
                let v = bo.uint32(data[unsafe::offsetof(hdr.version)..]) as Version
                if v != f.file_header.version {
                    return (nil, &FormatError { off: 0, msg: "mismatched ELF version", val: v })
                }
            }
            phoff = bo.uint32(data[unsafe::offsetof(hdr.phoff)..]) as int64
            phentsize = bo.uint16(data[unsafe::offsetof(hdr.phentsize)..]) as integer
            phnum = bo.uint16(data[unsafe::offsetof(hdr.phnum)..]) as integer
            shoff = bo.uint32(data[unsafe::offsetof(hdr.shoff)..]) as int64
            shentsize = bo.uint16(data[unsafe::offsetof(hdr.shentsize)..]) as integer
            shnum = bo.uint16(data[unsafe::offsetof(hdr.shnum)..]) as integer
            shstrndx = bo.uint16(data[unsafe::offsetof(hdr.shstrndx)..]) as integer
        }
        ELFCLASS64 => {
            let hdr = Header64 {}
            let data = ([byte])::with_length(unsafe::sizeof(hdr))
            {
                let (_, err) = sr.read_at(data, 0)
                if err != nil {
                    return (nil, err)
                }
            }
            f.file_header.type = bo.uint16(data[unsafe::offsetof(hdr.type)..]) as Type
            f.file_header.machine = bo.uint16(data[unsafe::offsetof(hdr.machine)..]) as Machine
            f.file_header.entry = bo.uint64(data[unsafe::offsetof(hdr.entry)..])
            {
                let v = bo.uint32(data[unsafe::offsetof(hdr.version)..]) as Version
                if v != f.file_header.version {
                    return (nil, &FormatError { off: 0, msg: "mismatched ELF version", val: v })
                }
            }
            phoff = bo.uint64(data[unsafe::offsetof(hdr.phoff)..]) as int64
            phentsize = bo.uint16(data[unsafe::offsetof(hdr.phentsize)..]) as integer
            phnum = bo.uint16(data[unsafe::offsetof(hdr.phnum)..]) as integer
            shoff = bo.uint64(data[unsafe::offsetof(hdr.shoff)..]) as int64
            shentsize = bo.uint16(data[unsafe::offsetof(hdr.shentsize)..]) as integer
            shnum = bo.uint16(data[unsafe::offsetof(hdr.shnum)..]) as integer
            shstrndx = bo.uint16(data[unsafe::offsetof(hdr.shstrndx)..]) as integer
        }
    }
    if shoff < 0 {
        return (nil, &FormatError { off: 0, msg: "invalid shoff", val: shoff })
    }
    if phoff < 0 {
        return (nil, &FormatError { off: 0, msg: "invalid phoff", val: phoff })
    }
    if shoff == 0 and shnum != 0 {
        return (nil, &FormatError { off: 0, msg: "invalid ELF shnum for shoff=0", val: shnum })
    }
    if shnum > 0 and shstrndx >= shnum {
        return (nil, &FormatError { off: 0, msg: "invalid ELF shstrndx", val: shstrndx })
    }
    let mutable want_phentsize: integer = 0
    let mutable want_shentsize: integer = 0
    when f.file_header.class is {
        ELFCLASS32 => {
            want_phentsize = 8 * 4
            want_shentsize = 10 * 4
        }
        ELFCLASS64 => {
            want_phentsize = 2 * 4 + 6 * 8
            want_shentsize = 4 * 4 + 6 * 8
        }
    }
    if phnum > 0 and phentsize < want_phentsize {
        return (nil, &FormatError { off: 0, msg: "invalid ELF phentsize", val: phentsize })
    }
    // If the number of sections is greater than or equal to SHN_LORESERVE
    // (0xff00), shnum has the value zero and the actual number of section
    // header table entries is contained in the sh_size field of the section
    // header at index 0.
    // If the number of segments is greater than or equal to 0xffff,
    // phnum has the value 0xffff, and the actual number of segments
    // is contained in the sh_info field of the section header at
    // index 0.
    const PN_XNUM = 0xffff
    if shoff > 0 and (shnum == 0 or phnum == PN_XNUM) {
        let mutable typ: uint32 = 0
        let mutable link: uint32 = 0
        let mutable info: uint32 = 0
        let mutable size: uint64 = 0
        sr.seek(shoff, io::SEEK_START)
        when f.file_header.class is {
            ELFCLASS32 => {
                let sh = &Section32 {}
                {
                    let err = binary::read(sr, bo, sh)
                    if err != nil {
                        return (nil, err)
                    }
                }
                size = sh.size as uint64
                typ = sh.type
                link = sh.link
                info = sh.info
            }
            ELFCLASS64 => {
                let sh = &Section64 {}
                {
                    let err = binary::read(sr, bo, sh)
                    if err != nil {
                        return (nil, err)
                    }
                }
                size = sh.size
                typ = sh.type
                link = sh.link
                info = sh.info
            }
        }
        if typ as SectionType != SHT_NULL {
            return (nil, &FormatError { off: shoff, msg: "invalid type of the initial section", val: typ as SectionType })
        }
        if shnum == 0 {
            if size < SHN_LORESERVE as uint64 {
                return (nil, &FormatError { off: shoff, msg: "invalid ELF shnum contained in sh_size", val: shnum })
            }
            shnum = size as integer
        }
        if phnum == PN_XNUM {
            if info < 0xffff {
                return (nil, &FormatError { off: shoff, msg: "invalid ELF phnum contained in sh_info", val: info })
            }
            phnum = info as integer
        }
        if shstrndx == SHN_XINDEX as integer {
            shstrndx = link as integer
            if shstrndx < SHN_LORESERVE as integer or shstrndx >= shnum {
                return (nil, &FormatError { off: shoff, msg: "invalid ELF shstrndx contained in sh_link", val: shstrndx })
            }
        }
    }
    let mutable c = saferio::slice_cap<&Prog>(phnum as uint64)
    if c < 0 {
        return (nil, &FormatError { off: 0, msg: "too many segments", val: phnum })
    }
    if phnum > 0 and ((1 << 64) - 1) / (phnum as uint64) < phentsize as uint64 {
        return (nil, &FormatError { off: 0, msg: "segment header overflow", val: phnum })
    }
    f.progs = ([&Prog])::with_capacity(c)
    let (phdata, mutable err) = saferio::read_data_at(sr, (phnum as uint64) * (phentsize as uint64), phoff)
    if err != nil {
        return (nil, err)
    }
    {
        let mutable i = 0
        while i < phnum {
            let off = (i as uintptr) * (phentsize as uintptr)
            let mutable p = &Prog {}
            when f.file_header.class is {
                ELFCLASS32 => {
                    let ph = Prog32 {}
                    p.prog_header = ProgHeader {
                        type: bo.uint32(phdata[off + unsafe::offsetof(ph.type)..]) as ProgType,
                        flags: bo.uint32(phdata[off + unsafe::offsetof(ph.flags)..]) as ProgFlag,
                        off: bo.uint32(phdata[off + unsafe::offsetof(ph.off)..]) as uint64,
                        vaddr: bo.uint32(phdata[off + unsafe::offsetof(ph.vaddr)..]) as uint64,
                        paddr: bo.uint32(phdata[off + unsafe::offsetof(ph.paddr)..]) as uint64,
                        filesz: bo.uint32(phdata[off + unsafe::offsetof(ph.filesz)..]) as uint64,
                        memsz: bo.uint32(phdata[off + unsafe::offsetof(ph.memsz)..]) as uint64,
                        align: bo.uint32(phdata[off + unsafe::offsetof(ph.align)..]) as uint64,
                    }
                }
                ELFCLASS64 => {
                    let ph = Prog64 {}
                    p.prog_header = ProgHeader {
                        type: bo.uint32(phdata[off + unsafe::offsetof(ph.type)..]) as ProgType,
                        flags: bo.uint32(phdata[off + unsafe::offsetof(ph.flags)..]) as ProgFlag,
                        off: bo.uint64(phdata[off + unsafe::offsetof(ph.off)..]),
                        vaddr: bo.uint64(phdata[off + unsafe::offsetof(ph.vaddr)..]),
                        paddr: bo.uint64(phdata[off + unsafe::offsetof(ph.paddr)..]),
                        filesz: bo.uint64(phdata[off + unsafe::offsetof(ph.filesz)..]),
                        memsz: bo.uint64(phdata[off + unsafe::offsetof(ph.memsz)..]),
                        align: bo.uint64(phdata[off + unsafe::offsetof(ph.align)..]),
                    }
                }
            }
            if p.prog_header.off as int64 < 0 {
                return (nil, &FormatError { off: phoff + (off as int64), msg: "invalid program header offset", val: p.prog_header.off })
            }
            if p.prog_header.filesz as int64 < 0 {
                return (nil, &FormatError { off: phoff + (off as int64), msg: "invalid program header file size", val: p.prog_header.filesz })
            }
            p.sr = io::new_section_reader(r, p.prog_header.off as int64, p.prog_header.filesz as int64)
            p.reader_at = p.sr
            f.progs = f.progs.appending(p)
            i += 1
        }
    }
    if shnum > 0 and shentsize < want_shentsize {
        return (nil, &FormatError { off: 0, msg: "invalid ELF shentsize", val: shentsize })
    }
    c = saferio::slice_cap<Section>(shnum as uint64)
    if c < 0 {
        return (nil, &FormatError { off: 0, msg: "too many sections", val: shnum })
    }
    if shnum > 0 and ((1 << 64) - 1) / (shnum as uint64) < shentsize as uint64 {
        return (nil, &FormatError { off: 0, msg: "section header overflow", val: shnum })
    }
    f.sections = ([&Section])::with_capacity(c)
    let mutable names = ([uint32])::with_capacity(c)
    let mutable shdata: [byte] = nil
    (shdata, err) = saferio::read_data_at(sr, (shnum as uint64) * (shentsize as uint64), shoff)
    if err != nil {
        return (nil, err)
    }
    {
        let mutable i = 0
        while i < shnum {
            let off = (i as uintptr) * (shentsize as uintptr)
            let mutable s = &Section {}
            when f.file_header.class is {
                ELFCLASS32 => {
                    let sh = Section32 {}
                    names = names.appending(bo.uint32(shdata[off + unsafe::offsetof(sh.name)..]))
                    s.section_header = SectionHeader {
                        type: bo.uint32(shdata[off + unsafe::offsetof(sh.type)..]) as SectionType,
                        flags: bo.uint32(shdata[off + unsafe::offsetof(sh.flags)..]) as SectionFlag,
                        addr: bo.uint32(shdata[off + unsafe::offsetof(sh.addr)..]) as uint64,
                        offset: bo.uint32(shdata[off + unsafe::offsetof(sh.off)..]) as uint64,
                        file_size: bo.uint32(shdata[off + unsafe::offsetof(sh.size)..]) as uint64,
                        link: bo.uint32(shdata[off + unsafe::offsetof(sh.link)..]),
                        info: bo.uint32(shdata[off + unsafe::offsetof(sh.info)..]),
                        addralign: bo.uint32(shdata[off + unsafe::offsetof(sh.addralign)..]) as uint64,
                        entsize: bo.uint32(shdata[off + unsafe::offsetof(sh.entsize)..]) as uint64,
                    }
                }
                ELFCLASS64 => {
                    let sh = Section64 {}
                    names = names.appending(bo.uint32(shdata[off + unsafe::offsetof(sh.name)..]))
                    s.section_header = SectionHeader {
                        type: bo.uint32(shdata[off + unsafe::offsetof(sh.type)..]) as SectionType,
                        flags: bo.uint64(shdata[off + unsafe::offsetof(sh.flags)..]) as SectionFlag,
                        offset: bo.uint64(shdata[off + unsafe::offsetof(sh.off)..]),
                        file_size: bo.uint64(shdata[off + unsafe::offsetof(sh.size)..]),
                        addr: bo.uint64(shdata[off + unsafe::offsetof(sh.addr)..]),
                        link: bo.uint32(shdata[off + unsafe::offsetof(sh.link)..]),
                        info: bo.uint32(shdata[off + unsafe::offsetof(sh.info)..]),
                        addralign: bo.uint64(shdata[off + unsafe::offsetof(sh.addralign)..]),
                        entsize: bo.uint64(shdata[off + unsafe::offsetof(sh.entsize)..]),
                    }
                }
            }
            if s.section_header.offset as int64 < 0 {
                return (nil, &FormatError { off: shoff + (off as int64), msg: "invalid section offset", val: s.section_header.offset as int64 })
            }
            if s.section_header.file_size as int64 < 0 {
                return (nil, &FormatError { off: shoff + (off as int64), msg: "invalid section size", val: s.section_header.file_size as int64 })
            }
            s.sr = io::new_section_reader(r, s.section_header.offset as int64, s.section_header.file_size as int64)
            if s.section_header.flags & SHF_COMPRESSED == 0 {
                s.reader_at = s.sr
                s.section_header.size = s.section_header.file_size
            } else {
                when f.file_header.class is {
                    ELFCLASS32 => {
                        let ch = Chdr32 {}
                        let chdata = ([byte])::with_length(unsafe::sizeof(ch))
                        {
                            let (_, err) = s.sr.read_at(chdata, 0)
                            if err != nil {
                                return (nil, err)
                            }
                        }
                        s.compression_type = bo.uint32(chdata[unsafe::offsetof(ch.type)..]) as CompressionType
                        s.section_header.size = bo.uint32(chdata[unsafe::offsetof(ch.size)..]) as uint64
                        s.section_header.addralign = bo.uint32(chdata[unsafe::offsetof(ch.addralign)..]) as uint64
                        s.compression_offset = unsafe::sizeof(ch) as int64
                    }
                    ELFCLASS64 => {
                        let ch = Chdr64 {}
                        let chdata = ([byte])::with_length(unsafe::sizeof(ch))
                        {
                            let (_, err) = s.sr.read_at(chdata, 0)
                            if err != nil {
                                return (nil, err)
                            }
                        }
                        s.compression_type = bo.uint32(chdata[unsafe::offsetof(ch.type)..]) as CompressionType
                        s.section_header.size = bo.uint64(chdata[unsafe::offsetof(ch.size)..])
                        s.section_header.addralign = bo.uint64(chdata[unsafe::offsetof(ch.addralign)..])
                        s.compression_offset = unsafe::sizeof(ch) as int64
                    }
                }
            }
            f.sections = f.sections.appending(s)
            i += 1
        }
    }
    if f.sections.length() == 0 {
        return (f, nil)
    }
    if shstrndx == 0 {
        return (f, nil)
    }
    let mutable shstr = f.sections[shstrndx]
    if shstr.section_header.type != SHT_STRTAB {
        return (nil, &FormatError { off: shoff + ((shstrndx * shentsize) as int64), msg: "invalid ELF section name string table type", val: shstr.section_header.type })
    }
    let mutable shstrtab: [byte] = nil
    (shstrtab, err) = shstr.data()
    if err != nil {
        return (nil, err)
    }
    for (i, s) in f.sections {
        let mutable ok: boolean = false
        (s.section_header.name, ok) = get_string(shstrtab, names[i] as integer)
        if not ok {
            return (nil, &FormatError { off: shoff + ((i * shentsize) as int64), msg: "bad section name index", val: names[i] })
        }
    }
    return (f, nil)
}

// File.get_symbols returns a slice of Symbols from parsing the symbol table
// with the given type, along with the associated string table.
function (mutable f: &File).get_symbols(typ: SectionType) -> ([Symbol], [byte], Error) {
    when f.file_header.class is {
        ELFCLASS64 => {
            return f.get_symbols64(typ)
        }
        ELFCLASS32 => {
            return f.get_symbols32(typ)
        }
    }
    return (nil, nil, errors::new("not implemented"))
}

// err_no_symbols is returned by `File.symbols` and `File.dynamic_symbols`
// if there is no such section in the File.
export let err_no_symbols = errors::new("no symbol section")

function (mutable f: &File).get_symbols32(typ: SectionType) -> ([Symbol], [byte], Error) {
    let mutable symtab_section = f.section_by_type(typ)
    if symtab_section == nil {
        return (nil, nil, err_no_symbols)
    }
    let (mutable data, mutable err) = symtab_section.data()
    if err != nil {
        return (nil, nil, fmt::errorf("cannot load symbol section: %w", err))
    }
    if data.length() == 0 {
        return (nil, nil, err_no_symbols)
    }
    if data.length() % SYM32_SIZE != 0 {
        return (nil, nil, errors::new("length of symbol section is not a multiple of SymSize"))
    }
    let mutable strdata: [byte] = nil
    (strdata, err) = f.string_table(symtab_section.section_header.link)
    if err != nil {
        return (nil, nil, fmt::errorf("cannot load string table section: %w", err))
    }
    data = data[SYM32_SIZE..]
    let mutable symbols = ([Symbol])::with_length(data.length() / SYM32_SIZE)
    let mutable i = 0
    let mutable sym = Sym32 {}
    while data.length() > 0 {
        sym.name = f.file_header.byte_order.uint32(data[0..<4])
        sym.value = f.file_header.byte_order.uint32(data[4..<8])
        sym.size = f.file_header.byte_order.uint32(data[8..<12])
        sym.info = data[12]
        sym.other = data[13]
        sym.shndx = f.file_header.byte_order.uint16(data[14..<16])
        let (str, _) = get_string(strdata, sym.name as integer)
        symbols[i].name = str
        symbols[i].info = sym.info
        symbols[i].other = sym.other
        symbols[i].section = sym.shndx as SectionIndex
        symbols[i].value = sym.value as uint64
        symbols[i].size = sym.size as uint64
        i += 1
        data = data[SYM32_SIZE..]
    }
    return (symbols, strdata, nil)
}

function (mutable f: &File).get_symbols64(typ: SectionType) -> ([Symbol], [byte], Error) {
    let mutable symtab_section = f.section_by_type(typ)
    if symtab_section == nil {
        return (nil, nil, err_no_symbols)
    }
    let (mutable data, mutable err) = symtab_section.data()
    if err != nil {
        return (nil, nil, fmt::errorf("cannot load symbol section: %w", err))
    }
    if data.length() == 0 {
        return (nil, nil, err_no_symbols)
    }
    if data.length() % SYM64_SIZE != 0 {
        return (nil, nil, errors::new("length of symbol section is not a multiple of Sym64Size"))
    }
    let mutable strdata: [byte] = nil
    (strdata, err) = f.string_table(symtab_section.section_header.link)
    if err != nil {
        return (nil, nil, fmt::errorf("cannot load string table section: %w", err))
    }
    data = data[SYM64_SIZE..]
    let mutable symbols = ([Symbol])::with_length(data.length() / SYM64_SIZE)
    let mutable i = 0
    let mutable sym = Sym64 {}
    while data.length() > 0 {
        sym.name = f.file_header.byte_order.uint32(data[0..<4])
        sym.info = data[4]
        sym.other = data[5]
        sym.shndx = f.file_header.byte_order.uint16(data[6..<8])
        sym.value = f.file_header.byte_order.uint64(data[8..<16])
        sym.size = f.file_header.byte_order.uint64(data[16..<24])
        let (str, _) = get_string(strdata, sym.name as integer)
        symbols[i].name = str
        symbols[i].info = sym.info
        symbols[i].other = sym.other
        symbols[i].section = sym.shndx as SectionIndex
        symbols[i].value = sym.value
        symbols[i].size = sym.size
        i += 1
        data = data[SYM64_SIZE..]
    }
    return (symbols, strdata, nil)
}

// get_string extracts a string from an ELF string table.
function get_string(section: [byte], start: integer) -> (string, boolean) {
    if start < 0 or start >= section.length() {
        return ("", false)
    }
    {
        let mutable end = start
        while end < section.length() {
            if section[end] == 0 {
                return (section[start..<end] as string, true)
            }
            end += 1
        }
    }
    return ("", false)
}

// File.section returns a section with the given name, or nil if no such
// section exists.
export function (f: &File).section(name: string) -> &Section {
    for s in f.sections {
        if s.section_header.name == name {
            return s
        }
    }
    return nil
}

// File.apply_relocations applies relocations to dst. rels is a relocations section
// in REL or RELA format.
function (mutable f: &File).apply_relocations(dst: [byte], rels: [byte]) -> Error {
    when {
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_X86_64 => {
            return f.apply_relocations_amd64(dst, rels)
        }
        f.file_header.class == ELFCLASS32 and f.file_header.machine == EM_386 => {
            return f.apply_relocations386(dst, rels)
        }
        f.file_header.class == ELFCLASS32 and f.file_header.machine == EM_ARM => {
            return f.apply_relocations_arm(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_AARCH64 => {
            return f.apply_relocations_arm64(dst, rels)
        }
        f.file_header.class == ELFCLASS32 and f.file_header.machine == EM_PPC => {
            return f.apply_relocations_ppc(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_PPC64 => {
            return f.apply_relocations_ppc64(dst, rels)
        }
        f.file_header.class == ELFCLASS32 and f.file_header.machine == EM_MIPS => {
            return f.apply_relocations_mips(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_MIPS => {
            return f.apply_relocations_mips64(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_LOONGARCH => {
            return f.apply_relocations_loong64(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_RISCV => {
            return f.apply_relocations_riscv64(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_S390 => {
            return f.apply_relocationss390x(dst, rels)
        }
        f.file_header.class == ELFCLASS64 and f.file_header.machine == EM_SPARCV9 => {
            return f.apply_relocations_sparc64(dst, rels)
        }
        _ => {
            return errors::new("applyRelocations: not implemented")
        }
    }
}

// can_apply_relocation reports whether we should try to apply a
// relocation to a DWARF data section, given a pointer to the symbol
// targeted by the relocation.
// Most relocations in DWARF data tend to be section-relative, but
// some target non-section symbols (for example, low_PC attrs on
// subprogram or compilation unit DIEs that target function symbols).
function can_apply_relocation(sym: &Symbol) -> boolean {
    return sym.section != SHN_UNDEF and sym.section < SHN_LORESERVE
}

function (mutable f: &File).apply_relocations_amd64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 32
        let t = (rela.info & 0xffff) as R_X86_64
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_X86_64_64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_X86_64_32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations386(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 8 != 0 {
        return errors::new("length of relocation section is not a multiple of 8")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rel = Rel32 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rel)
        let sym_no = rel.info >> 8
        let t = (rel.info & 0xff) as R_386
        if sym_no == 0 or sym_no > symbols.length() as uint32 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if t == R_386_32 {
            put_uint(f.file_header.byte_order, dst, rel.off as uint64, 4, sym.value, 0, true)
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_arm(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 8 != 0 {
        return errors::new("length of relocation section is not a multiple of 8")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rel = Rel32 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rel)
        let sym_no = rel.info >> 8
        let t = (rel.info & 0xff) as R_ARM
        if sym_no == 0 or sym_no > symbols.length() as uint32 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        when t is {
            R_ARM_ABS32 => {
                put_uint(f.file_header.byte_order, dst, rel.off as uint64, 4, sym.value, 0, true)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_arm64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 32
        let t = (rela.info & 0xffff) as R_AARCH64
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_AARCH64_ABS64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_AARCH64_ABS32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_ppc(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 12 != 0 {
        return errors::new("length of relocation section is not a multiple of 12")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela32 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 8
        let t = (rela.info & 0xff) as R_PPC
        if sym_no == 0 or sym_no > symbols.length() as uint32 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_PPC_ADDR32 => {
                put_uint(f.file_header.byte_order, dst, rela.off as uint64, 4, sym.value, rela.addend as int64, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_ppc64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 32
        let t = (rela.info & 0xffff) as R_PPC64
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_PPC64_ADDR64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_PPC64_ADDR32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_mips(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 8 != 0 {
        return errors::new("length of relocation section is not a multiple of 8")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rel = Rel32 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rel)
        let sym_no = rel.info >> 8
        let t = (rel.info & 0xff) as R_MIPS
        if sym_no == 0 or sym_no > symbols.length() as uint32 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        when t is {
            R_MIPS_32 => {
                put_uint(f.file_header.byte_order, dst, rel.off as uint64, 4, sym.value, 0, true)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_mips64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let mutable sym_no: uint64 = 0
        let mutable t: R_MIPS = 0
        if f.file_header.byte_order == binary::big_endian {
            sym_no = rela.info >> 32
            t = (rela.info & 0xff) as R_MIPS
        } else {
            sym_no = rela.info & 0xffffffff
            t = (rela.info >> 56) as R_MIPS
        }
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_MIPS_64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_MIPS_32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_loong64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let mutable sym_no: uint64 = 0
        let mutable t: R_LARCH = 0
        sym_no = rela.info >> 32
        t = (rela.info & 0xffff) as R_LARCH
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_LARCH_64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_LARCH_32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_riscv64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 32
        let t = (rela.info & 0xffff) as R_RISCV
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_RISCV_64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_RISCV_32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocationss390x(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 32
        let t = (rela.info & 0xffff) as R_390
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_390_64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_390_32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

function (mutable f: &File).apply_relocations_sparc64(dst: [byte], rels: [byte]) -> Error {
    if rels.length() % 24 != 0 {
        return errors::new("length of relocation section is not a multiple of 24")
    }
    let (mutable symbols, _, err) = f.get_symbols(SHT_SYMTAB)
    if err != nil {
        return err
    }
    let mutable b = bytes::new_reader(rels)
    let mutable rela = Rela64 {}
    while b.len() > 0 {
        binary::read(b, f.file_header.byte_order, &rela)
        let sym_no = rela.info >> 32
        let t = (rela.info & 0xff) as R_SPARC
        if sym_no == 0 or sym_no > symbols.length() as uint64 {
            continue
        }
        let sym = &symbols[sym_no - 1]
        if not can_apply_relocation(sym) {
            continue
        }
        when t is {
            R_SPARC_64 | R_SPARC_UA64 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 8, sym.value, rela.addend, false)
            }
            R_SPARC_32 | R_SPARC_UA32 => {
                put_uint(f.file_header.byte_order, dst, rela.off, 4, sym.value, rela.addend, false)
            }
        }
    }
    return nil
}

export function (mutable f: &File).dwarf() -> (&dwarf::Data, Error) {
    let dwarf_suffix = function(s: &Section) -> string {
        when {
            strings::has_prefix(s.section_header.name, ".debug_") => {
                return s.section_header.name[7..]
            }
            strings::has_prefix(s.section_header.name, ".zdebug_") => {
                return s.section_header.name[8..]
            }
            _ => {
                return ""
            }
        }
    }
    let section_data = function(i: integer, mutable s: &Section) -> ([byte], Error) {
        let (b, err) = s.data()
        if err != nil and b.length() as uint64 < s.section_header.size {
            return (nil, err)
        }
        if f.file_header.type == ET_EXEC {
            return (b, nil)
        }
        for r in f.sections {
            if r.section_header.type != SHT_RELA and r.section_header.type != SHT_REL {
                continue
            }
            if r.section_header.info as integer != i {
                continue
            }
            let (rd, mutable err) = r.data()
            if err != nil {
                return (nil, err)
            }
            err = f.apply_relocations(b, rd)
            if err != nil {
                return (nil, err)
            }
        }
        return (b, nil)
    }
    let mutable dat = { "abbrev": nil, "info": nil, "str": nil, "line": nil, "ranges": nil }
    for (i, s) in f.sections {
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
        let (b, err) = section_data(i, s)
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
        let (b, err) = section_data(i, s)
        if err != nil {
            return (nil, err)
        }
        if suffix == "types" {
            {
                let err = d.add_types(fmt::sprintf("types-%d", i), b)
                if err != nil {
                    return (nil, err)
                }
            }
        } else {
            {
                let err = d.add_section(".debug_" + suffix, b)
                if err != nil {
                    return (nil, err)
                }
            }
        }
    }
    return (d, nil)
}

// File.symbols returns the symbol table for f. The symbols will be listed in the order
// they appear in f.
// For compatibility with Go 1.0, Symbols omits the null symbol at index 0.
// After retrieving the symbols as symtab, an externally supplied index x
// corresponds to symtab[x-1], not symtab[x].
export function (mutable f: &File).symbols() -> ([Symbol], Error) {
    let (sym, _, err) = f.get_symbols(SHT_SYMTAB)
    return (sym, err)
}

// File.dynamic_symbols returns the dynamic symbol table for f. The symbols
// will be listed in the order they appear in f.
// If f has a symbol version table, the returned `File.symbols` will have
// initialized Version and Library fields.
// For compatibility with `File.symbols`, `File.dynamic_symbols` omits the null symbol at index 0.
// After retrieving the symbols as symtab, an externally supplied index x
// corresponds to symtab[x-1], not symtab[x].
export function (mutable f: &File).dynamic_symbols() -> ([Symbol], Error) {
    let (mutable sym, str, mutable err) = f.get_symbols(SHT_DYNSYM)
    if err != nil {
        return (nil, err)
    }
    let mutable has_versions: boolean = false
    (has_versions, err) = f.gnu_version_init(str)
    if err != nil {
        return (nil, err)
    }
    if has_versions {
        for i in 0..<sym.length() {
            (sym[i].has_version, sym[i].version_index, sym[i].version, sym[i].library) = f.gnu_version(i)
        }
    }
    return (sym, nil)
}

export struct ImportedSymbol {
    export name: string,
    export version: string,
    export library: string,
}

// File.imported_symbols returns the names of all symbols
// referred to by the binary f that are expected to be
// satisfied by other libraries at dynamic load time.
// It does not return weak symbols.
export function (mutable f: &File).imported_symbols() -> ([ImportedSymbol], Error) {
    let (sym, str, err) = f.get_symbols(SHT_DYNSYM)
    if err != nil {
        return (nil, err)
    }
    {
        let (_, err) = f.gnu_version_init(str)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable all: [ImportedSymbol] = nil
    for (i, s) in sym {
        if st_bind(s.info) == STB_GLOBAL and s.section == SHN_UNDEF {
            all = all.appending(ImportedSymbol { name: s.name })
            let mutable sym = &all[all.length() - 1]
            (_, _, sym.version, sym.library) = f.gnu_version(i)
        }
    }
    return (all, nil)
}

// VersionIndex is the type of a `Symbol` version index.
export type VersionIndex = uint16

// VersionIndex.is_hidden reports whether the symbol is hidden within the version.
// This means that the symbol can only be seen by specifying the exact version.
export function (vi: VersionIndex).is_hidden() -> boolean {
    return vi & 0x8000 != 0
}

// VersionIndex.index returns the version index.
// If this is the value 0, it means that the symbol is local,
// and is not visible externally.
// If this is the value 1, it means that the symbol is in the base version,
// and has no specific version; it may or may not match a
// `DynamicVersion.index` in the slice returned by `File.dynamic_versions`.
// Other values will match either `DynamicVersion.index`
// in the slice returned by `File.dynamic_versions`,
// or `DynamicVersionDep.index` in the Needs field
// of the elements of the slice returned by `File.dynamic_version_needs`.
// In general, a defined symbol will have an index referring
// to DynamicVersions, and an undefined symbol will have an index
// referring to some version in DynamicVersionNeeds.
export function (vi: VersionIndex).index() -> uint16 {
    return (vi & 0x7fff) as uint16
}

// DynamicVersion is a version defined by a dynamic object.
// This describes entries in the ELF SHT_GNU_verdef section.
// We assume that the vd_version field is 1.
// Note that the name of the version appears here;
// it is not in the first Deps entry as it is in the ELF file.
export struct DynamicVersion {
    export name: string,
    export index: uint16,
    export flags: DynamicVersionFlag,
    export deps: [string],
}

// DynamicVersionNeed describes a shared library needed by a dynamic object,
// with a list of the versions needed from that shared library.
// This describes entries in the ELF SHT_GNU_verneed section.
// We assume that the vn_version field is 1.
export struct DynamicVersionNeed {
    export name: string,
    export needs: [DynamicVersionDep],
}

// DynamicVersionDep is a version needed from some shared library.
export struct DynamicVersionDep {
    export flags: DynamicVersionFlag,
    export index: uint16,
    export dep: string,
}

// File.dynamic_versions_inner returns version information for a dynamic object.
function (mutable f: &File).dynamic_versions_inner(str: [byte]) -> Error {
    if f.dyn_vers != nil {
        return nil
    }
    let mutable vd = f.section_by_type(SHT_GNU_VERDEF)
    if vd == nil {
        return nil
    }
    let (d, _) = vd.data()
    let mutable dyn_vers: [DynamicVersion] = nil
    let mutable i = 0
    loop {
        if i + 20 > d.length() {
            break
        }
        let version = f.file_header.byte_order.uint16(d[i..<i + 2])
        if version != 1 {
            return &FormatError { off: (vd.section_header.offset + (i as uint64)) as int64, msg: "unexpected dynamic version", val: version }
        }
        let flags = f.file_header.byte_order.uint16(d[i + 2..<i + 4]) as DynamicVersionFlag
        let ndx = f.file_header.byte_order.uint16(d[i + 4..<i + 6])
        let cnt = f.file_header.byte_order.uint16(d[i + 6..<i + 8])
        let aux = f.file_header.byte_order.uint32(d[i + 12..<i + 16])
        let next = f.file_header.byte_order.uint32(d[i + 16..<i + 20])
        if cnt == 0 {
            return &FormatError { off: (vd.section_header.offset + (i as uint64)) as int64, msg: "dynamic version has no name", val: nil }
        }
        let mutable name: string = ""
        let mutable dep_name: string = ""
        let mutable deps: [string] = nil
        let mutable j = i + (aux as integer)
        {
            let mutable c = 0
            while c < cnt as integer {
                if j + 8 > d.length() {
                    break
                }
                let vname = f.file_header.byte_order.uint32(d[j..<j + 4])
                let vnext = f.file_header.byte_order.uint32(d[j + 4..<j + 8])
                (dep_name, _) = get_string(str, vname as integer)
                if c == 0 {
                    name = dep_name
                } else {
                    deps = deps.appending(dep_name)
                }
                if vnext == 0 {
                    break
                }
                j += vnext as integer
                c += 1
            }
        }
        dyn_vers = dyn_vers.appending(DynamicVersion { name: name, index: ndx, flags: flags, deps: deps })
        if next == 0 {
            break
        }
        i += next as integer
    }
    f.dyn_vers = dyn_vers
    return nil
}

// File.dynamic_versions returns version information for a dynamic object.
export function (mutable f: &File).dynamic_versions() -> ([DynamicVersion], Error) {
    if f.dyn_vers == nil {
        let (_, str, mutable err) = f.get_symbols(SHT_DYNSYM)
        if err != nil {
            return (nil, err)
        }
        let mutable has_versions: boolean = false
        (has_versions, err) = f.gnu_version_init(str)
        if err != nil {
            return (nil, err)
        }
        if not has_versions {
            return (nil, errors::new("DynamicVersions: missing version table"))
        }
    }
    return (f.dyn_vers, nil)
}

// File.dynamic_version_needs_inner returns version dependencies for a dynamic object.
function (mutable f: &File).dynamic_version_needs_inner(str: [byte]) -> Error {
    if f.dyn_ver_needs != nil {
        return nil
    }
    let mutable vn = f.section_by_type(SHT_GNU_VERNEED)
    if vn == nil {
        return nil
    }
    let (d, _) = vn.data()
    let mutable dyn_ver_needs: [DynamicVersionNeed] = nil
    let mutable i = 0
    loop {
        if i + 16 > d.length() {
            break
        }
        let vers = f.file_header.byte_order.uint16(d[i..<i + 2])
        if vers != 1 {
            return &FormatError { off: (vn.section_header.offset + (i as uint64)) as int64, msg: "unexpected dynamic need version", val: vers }
        }
        let cnt = f.file_header.byte_order.uint16(d[i + 2..<i + 4])
        let fileoff = f.file_header.byte_order.uint32(d[i + 4..<i + 8])
        let aux = f.file_header.byte_order.uint32(d[i + 8..<i + 12])
        let next = f.file_header.byte_order.uint32(d[i + 12..<i + 16])
        let (file, _) = get_string(str, fileoff as integer)
        let mutable deps: [DynamicVersionDep] = nil
        let mutable j = i + (aux as integer)
        {
            let mutable c = 0
            while c < cnt as integer {
                if j + 16 > d.length() {
                    break
                }
                let flags = f.file_header.byte_order.uint16(d[j + 4..<j + 6]) as DynamicVersionFlag
                let index = f.file_header.byte_order.uint16(d[j + 6..<j + 8])
                let nameoff = f.file_header.byte_order.uint32(d[j + 8..<j + 12])
                let next = f.file_header.byte_order.uint32(d[j + 12..<j + 16])
                let (dep_name, _) = get_string(str, nameoff as integer)
                deps = deps.appending(DynamicVersionDep { flags: flags, index: index, dep: dep_name })
                if next == 0 {
                    break
                }
                j += next as integer
                c += 1
            }
        }
        dyn_ver_needs = dyn_ver_needs.appending(DynamicVersionNeed { name: file, needs: deps })
        if next == 0 {
            break
        }
        i += next as integer
    }
    f.dyn_ver_needs = dyn_ver_needs
    return nil
}

// File.dynamic_version_needs returns version dependencies for a dynamic object.
export function (mutable f: &File).dynamic_version_needs() -> ([DynamicVersionNeed], Error) {
    if f.dyn_ver_needs == nil {
        let (_, str, mutable err) = f.get_symbols(SHT_DYNSYM)
        if err != nil {
            return (nil, err)
        }
        let mutable has_versions: boolean = false
        (has_versions, err) = f.gnu_version_init(str)
        if err != nil {
            return (nil, err)
        }
        if not has_versions {
            return (nil, errors::new("DynamicVersionNeeds: missing version table"))
        }
    }
    return (f.dyn_ver_needs, nil)
}

// File.gnu_version_init parses the GNU version tables
// for use by calls to gnuVersion.
// It reports whether any version tables were found.
function (mutable f: &File).gnu_version_init(str: [byte]) -> (boolean, Error) {
    let mutable vs = f.section_by_type(SHT_GNU_VERSYM)
    if vs == nil {
        return (false, nil)
    }
    let (d, _) = vs.data()
    f.gnu_versym = d
    {
        let err = f.dynamic_versions_inner(str)
        if err != nil {
            return (false, err)
        }
    }
    {
        let err = f.dynamic_version_needs_inner(str)
        if err != nil {
            return (false, err)
        }
    }
    return (true, nil)
}

// File.gnu_version adds Library and Version information to sym,
// which came from offset i of the symbol table.
function (f: &File).gnu_version(mutable i: integer) -> (boolean, VersionIndex, string, string) {
    i = (i + 1) * 2
    if i >= f.gnu_versym.length() {
        return (false, 0, "", "")
    }
    let s = f.gnu_versym[i..]
    if s.length() < 2 {
        return (false, 0, "", "")
    }
    let vi = f.file_header.byte_order.uint16(s) as VersionIndex
    let ndx = vi.index()
    if ndx == 0 or ndx == 1 {
        return (true, vi, "", "")
    }
    for v in f.dyn_ver_needs {
        for n in v.needs {
            if ndx == n.index {
                return (true, vi, n.dep, v.name)
            }
        }
    }
    for v in f.dyn_vers {
        if ndx == v.index {
            return (true, vi, v.name, "")
        }
    }
    return (false, 0, "", "")
}

// File.imported_libraries returns the names of all libraries
// referred to by the binary f that are expected to be
// linked with the binary at dynamic link time.
export function (mutable f: &File).imported_libraries() -> ([string], Error) {
    return f.dyn_string(DT_NEEDED)
}

// File.dyn_string returns the strings listed for the given tag in the file's dynamic
// section.
// The tag must be one that takes string values: `DT_NEEDED`, `DT_SONAME`, `DT_RPATH`, or
// `DT_RUNPATH`.
export function (mutable f: &File).dyn_string(tag: DynTag) -> ([string], Error) {
    when tag is {
        DT_NEEDED | DT_SONAME | DT_RPATH | DT_RUNPATH => {
        }
        _ => {
            return (nil, fmt::errorf("non-string-valued tag %v", tag))
        }
    }
    let mutable ds = f.section_by_type(SHT_DYNAMIC)
    if ds == nil {
        return (nil, nil)
    }
    let (mutable d, mutable err) = ds.data()
    if err != nil {
        return (nil, err)
    }
    let mutable dyn_size = 8
    if f.file_header.class == ELFCLASS64 {
        dyn_size = 16
    }
    if d.length() % dyn_size != 0 {
        return (nil, errors::new("length of dynamic section is not a multiple of dynamic entry size"))
    }
    let mutable str: [byte] = nil
    (str, err) = f.string_table(ds.section_header.link)
    if err != nil {
        return (nil, err)
    }
    let mutable all: [string] = nil
    while d.length() > 0 {
        let mutable t: DynTag = 0
        let mutable v: uint64 = 0
        when f.file_header.class is {
            ELFCLASS32 => {
                t = f.file_header.byte_order.uint32(d[0..<4]) as DynTag
                v = f.file_header.byte_order.uint32(d[4..<8]) as uint64
                d = d[8..]
            }
            ELFCLASS64 => {
                t = f.file_header.byte_order.uint64(d[0..<8]) as DynTag
                v = f.file_header.byte_order.uint64(d[8..<16])
                d = d[16..]
            }
        }
        if t == tag {
            let (s, ok) = get_string(str, v as integer)
            if ok {
                all = all.appending(s)
            }
        }
    }
    return (all, nil)
}

// File.dyn_value returns the values listed for the given tag in the file's dynamic
// section.
export function (mutable f: &File).dyn_value(tag: DynTag) -> ([uint64], Error) {
    let mutable ds = f.section_by_type(SHT_DYNAMIC)
    if ds == nil {
        return (nil, nil)
    }
    let (mutable d, err) = ds.data()
    if err != nil {
        return (nil, err)
    }
    let mutable dyn_size = 8
    if f.file_header.class == ELFCLASS64 {
        dyn_size = 16
    }
    if d.length() % dyn_size != 0 {
        return (nil, errors::new("length of dynamic section is not a multiple of dynamic entry size"))
    }
    let mutable vals: [uint64] = nil
    while d.length() > 0 {
        let mutable t: DynTag = 0
        let mutable v: uint64 = 0
        when f.file_header.class is {
            ELFCLASS32 => {
                t = f.file_header.byte_order.uint32(d[0..<4]) as DynTag
                v = f.file_header.byte_order.uint32(d[4..<8]) as uint64
                d = d[8..]
            }
            ELFCLASS64 => {
                t = f.file_header.byte_order.uint64(d[0..<8]) as DynTag
                v = f.file_header.byte_order.uint64(d[8..<16])
                d = d[16..]
            }
        }
        if t == tag {
            vals = vals.appending(v)
        }
    }
    return (vals, nil)
}

struct NobitsSectionReader {}

export function (&NobitsSectionReader).read_at(p: [byte], off: int64) -> (integer, Error) {
    return (0, errors::new("unexpected read from SHT_NOBITS section"))
}

// put_uint writes a relocation to slice
// at offset start of length length (4 or 8 bytes),
// adding sym+addend to the existing value if readUint is true,
// or just writing sym+addend if readUint is false.
// If the write would extend beyond the end of slice, putUint does nothing.
// If the addend is negative, putUint does nothing.
// If the addition would overflow, putUint does nothing.
function put_uint(byte_order: binary::ByteOrder, slice: [byte], start: uint64, length: uint64, sym: uint64, addend: int64, read_uint: boolean) {
    if start + length > slice.length() as uint64 or math::MAX_UINT64 - start < length {
        return
    }
    if addend < 0 {
        return
    }
    let s = slice[start..<start + length]
    when length is {
        4 => {
            let mutable ae = addend as uint32
            if read_uint {
                ae += byte_order.uint32(s)
            }
            byte_order.put_uint32(s, (sym as uint32) + ae)
        }
        8 => {
            let mutable ae = addend as uint64
            if read_uint {
                ae += byte_order.uint64(s)
            }
            byte_order.put_uint64(s, sym + ae)
        }
        _ => {
            panic("can't happen")
        }
    }
}

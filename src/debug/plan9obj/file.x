// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package plan9obj implements access to Plan 9 a.out object files.
// 
// # Security
// 
// This package is not designed to be hardened against adversarial inputs, and is
// outside the scope of https://go.dev/security/policy. In particular, only basic
// validation is done when parsing object files. As such, care should be taken when
// parsing untrusted inputs, as parsing malformed files may consume significant
// resources, or cause panics.
// 

// Translated from go1.27.5 src/debug/plan9obj/file.go
module plan9obj

import encoding.binary
import errors
import fmt
import internal.saferio
import io
import os

// A FileHeader represents a Plan 9 a.out file header.
export struct FileHeader {
    export magic: uint32,
    export bss: uint32,
    export entry: uint64,
    export ptr_size: integer,
    export load_address: uint64,
    export hdr_size: uint64,
}

// A File represents an open Plan 9 a.out file.
export struct File {
    export file_header: FileHeader,
    export sections: [&Section],
    closer: io::Closer,
}

// A SectionHeader represents a single Plan 9 a.out section header.
// This structure doesn't exist on-disk, but eases navigation
// through the object file.
export struct SectionHeader {
    export name: string,
    export size: uint32,
    export offset: uint32,
}

// A Section represents a single section in a Plan 9 a.out file.
export struct Section {
    export section_header: SectionHeader,
    export reader_at: io::ReaderAt,
    sr: &io::SectionReader,
}

export function (self_recv: Section).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.reader_at.read_at(p, off)
}

// Section.data reads and returns the contents of the Plan 9 a.out section.
export function (s: &Section).data() -> ([byte], Error) {
    return saferio::read_data_at(s.sr, s.section_header.size as uint64, 0)
}

// Section.open returns a new ReadSeeker reading the Plan 9 a.out section.
export function (s: &Section).open() -> io::ReadSeeker {
    return io::new_section_reader(s.sr, 0, (1 << 63) - 1)
}

// A Symbol represents an entry in a Plan 9 a.out symbol table section.
export struct Sym {
    export value: uint64,
    export type: character,
    export name: string,
}

// FormatError is returned by some operations if the data does
// not have the correct format for an object file.
struct FormatError {
    off: integer,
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

// open opens the named file using `os::open` and prepares it for use as a Plan 9 a.out binary.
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

function parse_magic(magic: [byte]) -> (uint32, Error) {
    let m = binary::big_endian.uint32(magic)
    when m is {
        MAGIC386 | MAGIC_AMD64 | MAGIC_ARM => {
            return (m, nil)
        }
    }
    return (0, &FormatError { off: 0, msg: "bad magic number", val: magic })
}

// new_file creates a new `File` for accessing a Plan 9 binary in an underlying reader.
// The Plan 9 binary is expected to start at position 0 in the ReaderAt.
export function new_file(r: io::ReaderAt) -> (&File, Error) {
    let sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let magic: [byte; 4] = ([byte; 4])::zero()
    {
        let (_, err) = r.read_at(magic[..], 0)
        if err != nil {
            return (nil, err)
        }
    }
    let (_, err) = parse_magic(magic[..])
    if err != nil {
        return (nil, err)
    }
    let ph = &Prog {}
    {
        let err = binary::read(sr, binary::big_endian, ph)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable f = &File { file_header: FileHeader {
        magic: ph.magic,
        bss: ph.bss,
        entry: ph.entry as uint64,
        ptr_size: 4,
        load_address: 0x1000,
        hdr_size: 4 * 8,
    } }
    if ph.magic & MAGIC64 != 0 {
        {
            let err = binary::read(sr, binary::big_endian, &f.file_header.entry)
            if err != nil {
                return (nil, err)
            }
        }
        f.file_header.ptr_size = 8
        f.file_header.load_address = 0x200000
        f.file_header.hdr_size += 8
    }
    let sects: [struct { name: string, size: uint32 }] = [
        struct { name: string, size: uint32 } { name: "text", size: ph.text },
        struct { name: string, size: uint32 } { name: "data", size: ph.data },
        struct { name: string, size: uint32 } { name: "syms", size: ph.syms },
        struct { name: string, size: uint32 } { name: "spsz", size: ph.spsz },
        struct { name: string, size: uint32 } { name: "pcsz", size: ph.pcsz }
    ]
    f.sections = ([&Section])::with_length(5)
    let mutable off = f.file_header.hdr_size as uint32
    for (i, sect) in sects {
        let mutable s = &Section {}
        s.section_header = SectionHeader { name: sect.name, size: sect.size, offset: off }
        off += sect.size
        s.sr = io::new_section_reader(r, s.section_header.offset as int64, s.section_header.size as int64)
        s.reader_at = s.sr
        f.sections[i] = s
    }
    return (f, nil)
}

function walksymtab(data: [byte], ptrsz: integer, fn: (Sym_inner) -> Error) -> Error {
    let order: binary::ByteOrder = binary::big_endian
    let mutable s = Sym_inner {}
    let mutable p = data
    while p.length() >= 4 {
        if p.length() < ptrsz {
            return &FormatError { off: data.length(), msg: "unexpected EOF", val: nil }
        }
        if ptrsz == 8 {
            s.value = order.uint64(p[0..<8])
            p = p[8..]
        } else {
            s.value = order.uint32(p[0..<4]) as uint64
            p = p[4..]
        }
        if p.length() < 1 {
            return &FormatError { off: data.length(), msg: "unexpected EOF", val: nil }
        }
        let typ = p[0] & 0x7F
        s.typ = typ
        p = p[1..]
        let mutable i: integer = 0
        let mutable nnul: integer = 0
        {
            i = 0
            while i < p.length() {
                if p[i] == 0 {
                    nnul = 1
                    break
                }
                i += 1
            }
        }
        when typ is {
            'z' | 'Z' => {
                p = p[i + nnul..]
                {
                    i = 0
                    while i + 2 <= p.length() {
                        if p[i] == 0 and p[i + 1] == 0 {
                            nnul = 2
                            break
                        }
                        i += 2
                    }
                }
            }
        }
        if p.length() < i + nnul {
            return &FormatError { off: data.length(), msg: "unexpected EOF", val: nil }
        }
        s.name = p[0..<i]
        i += nnul
        p = p[i..]
        fn(s)
    }
    return nil
}

// new_table decodes the Go symbol table in data,
// returning an in-memory representation.
function new_table(symtab: [byte], ptrsz: integer) -> ([Sym], Error) {
    let mutable n: integer = 0
    let mutable err = walksymtab(symtab, ptrsz, function(s: Sym_inner) -> Error {
        n += 1
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    let mutable fname = ({uint16: string})::new()
    let mutable syms = ([Sym])::with_capacity(n)
    err = walksymtab(symtab, ptrsz, function(s: Sym_inner) -> Error {
        let n = syms.length()
        syms = syms[0..<n + 1]
        let mutable ts = &syms[n]
        ts.type = s.typ as character
        ts.value = s.value
        when s.typ is {
            'z' | 'Z' => {
                {
                    let mutable i = 0
                    while i < s.name.length() {
                        let elt_idx = binary::big_endian.uint16(s.name[i..<i + 2])
                        let (elt, ok) = fname[elt_idx]
                        if not ok {
                            return &FormatError { off: -1, msg: "bad filename code", val: elt_idx }
                        }
                        {
                            let n = ts.name.length()
                            if n > 0 and ts.name[n - 1] != '/' {
                                ts.name += "/"
                            }
                        }
                        ts.name += elt
                        i += 2
                    }
                }
            }
            _ => {
                ts.name = s.name as string
            }
        }
        when s.typ is {
            'f' => {
                fname[s.value as uint16] = ts.name
            }
        }
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    return (syms, nil)
}

// err_no_symbols is returned by `File.symbols` if there is no such section
// in the File.
export let err_no_symbols = errors::new("no symbol section")

// File.symbols returns the symbol table for f.
export function (mutable f: &File).symbols() -> ([Sym], Error) {
    let mutable symtab_section = f.section("syms")
    if symtab_section == nil {
        return (nil, err_no_symbols)
    }
    let (symtab, err) = symtab_section.data()
    if err != nil {
        return (nil, errors::new("cannot load symbol section"))
    }
    return new_table(symtab, f.file_header.ptr_size)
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

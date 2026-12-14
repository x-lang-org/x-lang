// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/macho/fat.go
module macho

import encoding.binary
import fmt
import internal.saferio
import io
import os
import debug.dwarf

// A FatFile is a Mach-O universal binary that contains at least one architecture.
export struct FatFile {
    export magic: uint32,
    export arches: [FatArch],
    closer: io::Closer,
}

// A FatArchHeader represents a fat header for a specific image architecture.
export struct FatArchHeader {
    export cpu: Cpu,
    export sub_cpu: uint32,
    export offset: uint32,
    export size: uint32,
    export align: uint32,
}

const FAT_ARCH_HEADER_SIZE = 5 * 4

// A FatArch is a Mach-O File inside a FatFile.
export struct FatArch {
    export fat_arch_header: FatArchHeader,
    export file: &File,
}

export function (self_recv: FatArch).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: FatArch).dwarf() -> (&dwarf::Data, Error) {
    return self_recv.file.dwarf()
}

export function (self_recv: FatArch).imported_libraries() -> ([string], Error) {
    return self_recv.file.imported_libraries()
}

export function (self_recv: FatArch).imported_symbols() -> ([string], Error) {
    return self_recv.file.imported_symbols()
}

export function (self_recv: FatArch).section(name: string) -> &Section {
    return self_recv.file.section(name)
}

export function (self_recv: FatArch).segment(name: string) -> &Segment {
    return self_recv.file.segment(name)
}

function (self_recv: FatArch).parse_symtab(symdat: [byte], strtab: [byte], cmddat: [byte], hdr: &SymtabCmd, offset: int64) -> (&Symtab, Error) {
    return self_recv.file.parse_symtab(symdat, strtab, cmddat, hdr, offset)
}

function (self_recv: FatArch).push_section(sh: &Section, r: io::ReaderAt) -> Error {
    return self_recv.file.push_section(sh, r)
}

// err_not_fat is returned from `new_fat_file` or `open_fat` when the file is not a
// universal binary but may be a thin binary, based on its magic number.
export let err_not_fat = &FormatError { off: 0, msg: "not a fat Mach-O file", val: nil }

// new_fat_file creates a new `FatFile` for accessing all the Mach-O images in a
// universal binary. The Mach-O binary is expected to start at position 0 in
// the ReaderAt.
export function new_fat_file(r: io::ReaderAt) -> (&FatFile, Error) {
    let mutable ff = FatFile {}
    let sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let mutable err = binary::read(sr, binary::big_endian, &ff.magic)
    if err != nil {
        return (nil, &FormatError { off: 0, msg: "error reading magic number", val: nil })
    } else if ff.magic != MAGIC_FAT {
        let buf: [byte; 4] = ([byte; 4])::zero()
        binary::big_endian.put_uint32(buf[..], ff.magic)
        let le_magic = binary::little_endian.uint32(buf[..])
        if le_magic == MAGIC32 or le_magic == MAGIC64 {
            return (nil, err_not_fat)
        } else {
            return (nil, &FormatError { off: 0, msg: "invalid magic number", val: nil })
        }
    }
    let mutable offset = 4 as int64
    let mutable narch: uint32 = 0
    err = binary::read(sr, binary::big_endian, &narch)
    if err != nil {
        return (nil, &FormatError { off: offset, msg: "invalid fat_header", val: nil })
    }
    offset += 4
    if narch < 1 {
        return (nil, &FormatError { off: offset, msg: "file contains no images", val: nil })
    }
    let mutable seen_arches = ({uint64: boolean})::new()
    let mutable macho_type: Type = 0
    let c = saferio::slice_cap<FatArch>(narch as uint64)
    if c < 0 {
        return (nil, &FormatError { off: offset, msg: "too many images", val: nil })
    }
    ff.arches = ([FatArch])::with_capacity(c)
    {
        let mutable i = 0 as uint32
        while i < narch {
            let mutable fa = FatArch {}
            err = binary::read(sr, binary::big_endian, &fa.fat_arch_header)
            if err != nil {
                return (nil, &FormatError { off: offset, msg: "invalid fat_arch header", val: nil })
            }
            offset += FAT_ARCH_HEADER_SIZE
            let fr = io::new_section_reader(r, fa.fat_arch_header.offset as int64, fa.fat_arch_header.size as int64)
            (fa.file, err) = new_file(fr)
            if err != nil {
                return (nil, err)
            }
            let seen_arch = ((fa.fat_arch_header.cpu as uint64) << 32) | (fa.fat_arch_header.sub_cpu as uint64)
            {
                let (o, k) = seen_arches[seen_arch]
                if o or k {
                    return (nil, &FormatError { off: offset, msg: fmt::sprintf("duplicate architecture cpu=%v, subcpu=%#x", fa.fat_arch_header.cpu, fa.fat_arch_header.sub_cpu), val: nil })
                }
            }
            seen_arches[seen_arch] = true
            if i == 0 {
                macho_type = fa.file.file_header.type
            } else {
                if fa.file.file_header.type != macho_type {
                    return (nil, &FormatError { off: offset, msg: fmt::sprintf("Mach-O type for architecture #%d (type=%#x) does not match first (type=%#x)", i, fa.file.file_header.type, macho_type), val: nil })
                }
            }
            ff.arches = ff.arches.appending(fa)
            i += 1
        }
    }
    return (&ff, nil)
}

// open_fat opens the named file using `os::open` and prepares it for use as a Mach-O
// universal binary.
export function open_fat(name: string) -> (&FatFile, Error) {
    let (mutable f, mutable err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    let mutable ff: &FatFile = nil
    (ff, err) = new_fat_file(f)
    if err != nil {
        f.close()
        return (nil, err)
    }
    ff.closer = f
    return (ff, nil)
}

export function (mutable ff: &FatFile).close() -> Error {
    let mutable err: Error = nil
    if ff.closer != nil {
        err = ff.closer.close()
        ff.closer = nil
    }
    return err
}

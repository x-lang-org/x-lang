// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package pe implements access to PE (Microsoft Windows Portable Executable) files.
// 
// # Security
// 
// This package is not designed to be hardened against adversarial inputs, and is
// outside the scope of https://go.dev/security/policy. In particular, only basic
// validation is done when parsing object files. As such, care should be taken when
// parsing untrusted inputs, as parsing malformed files may consume significant
// resources, or cause panics.
// 

// Translated from go1.27.5 src/debug/pe/file.go
module pe

import bytes
import compress.zlib
import debug.dwarf
import encoding.binary
import errors
import fmt
import internal.saferio
import io
import os
import strings

// A File represents an open PE file.
export struct File {
    export file_header: FileHeader,
    export optional_header: any,
    export sections: [&Section],
    export symbols: [&Symbol],
    export coff_symbols: [COFFSymbol],
    export string_table: StringTable,
    closer: io::Closer,
}

// open opens the named file using `os::open` and prepares it for use as a PE binary.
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

// new_file creates a new `File` for accessing a PE binary in an underlying reader.
export function new_file(r: io::ReaderAt) -> (&File, Error) {
    let mutable f = &File {}
    let mutable sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let dosheader: [byte; 96] = ([byte; 96])::zero()
    {
        let (_, err) = r.read_at(dosheader[0..], 0)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable base: int64 = 0
    if dosheader[0] == 'M' and dosheader[1] == 'Z' {
        let signoff = binary::little_endian.uint32(dosheader[0x3c..]) as int64
        let sign: [byte; 4] = ([byte; 4])::zero()
        {
            let (_, err) = r.read_at(sign[..], signoff)
            if err != nil {
                return (nil, err)
            }
        }
        if not (sign[0] == 'P' and sign[1] == 'E' and sign[2] == 0 and sign[3] == 0) {
            return (nil, fmt::errorf("invalid PE file signature: % x", sign))
        }
        base = signoff + 4
    } else {
        base = 0 as int64
    }
    sr.seek(base, io::SEEK_START)
    {
        let err = binary::read(sr, binary::little_endian, &f.file_header)
        if err != nil {
            return (nil, err)
        }
    }
    when f.file_header.machine is {
        IMAGE_FILE_MACHINE_AMD64 | IMAGE_FILE_MACHINE_ARM64 | IMAGE_FILE_MACHINE_ARMNT | IMAGE_FILE_MACHINE_I386 | IMAGE_FILE_MACHINE_RISCV32 | IMAGE_FILE_MACHINE_RISCV64 | IMAGE_FILE_MACHINE_RISCV128 | IMAGE_FILE_MACHINE_UNKNOWN => {
        }
        _ => {
            return (nil, fmt::errorf("unrecognized PE machine: %#x", f.file_header.machine))
        }
    }
    let mutable err: Error = nil
    (f.string_table, err) = read_string_table(&f.file_header, sr)
    if err != nil {
        return (nil, err)
    }
    (f.coff_symbols, err) = read_coff_symbols(&f.file_header, sr)
    if err != nil {
        return (nil, err)
    }
    (f.symbols, err) = remove_aux_symbols(f.coff_symbols, f.string_table)
    if err != nil {
        return (nil, err)
    }
    (_, err) = sr.seek(base + (binary::size(f.file_header) as int64), io::SEEK_START)
    if err != nil {
        return (nil, err)
    }
    (f.optional_header, err) = read_optional_header(sr, f.file_header.size_of_optional_header)
    if err != nil {
        return (nil, err)
    }
    f.sections = ([&Section])::with_length(f.file_header.number_of_sections)
    {
        let mutable i = 0
        while i < f.file_header.number_of_sections as integer {
            let mutable sh = &SectionHeader32 {}
            {
                let err = binary::read(sr, binary::little_endian, sh)
                if err != nil {
                    return (nil, err)
                }
            }
            let (name, err) = sh.full_name(f.string_table)
            if err != nil {
                return (nil, err)
            }
            let mutable s = &Section {}
            s.section_header = SectionHeader {
                name: name,
                virtual_size: sh.virtual_size,
                virtual_address: sh.virtual_address,
                size: sh.size_of_raw_data,
                offset: sh.pointer_to_raw_data,
                pointer_to_relocations: sh.pointer_to_relocations,
                pointer_to_line_numbers: sh.pointer_to_line_numbers,
                number_of_relocations: sh.number_of_relocations,
                number_of_line_numbers: sh.number_of_line_numbers,
                characteristics: sh.characteristics,
            }
            let mutable r2 = r
            if sh.pointer_to_raw_data == 0 {
                r2 = &NobitsSectionReader {}
            }
            s.sr = io::new_section_reader(r2, s.section_header.offset as int64, s.section_header.size as int64)
            s.reader_at = s.sr
            f.sections[i] = s
            i += 1
        }
    }
    for i in 0..<f.sections.length() {
        let mutable err: Error = nil
        (f.sections[i].relocs, err) = read_relocs(&f.sections[i].section_header, sr)
        if err != nil {
            return (nil, err)
        }
    }
    return (f, nil)
}

struct NobitsSectionReader {}

export function (&NobitsSectionReader).read_at(p: [byte], off: int64) -> (integer, Error) {
    return (0, errors::new("unexpected read from section with uninitialized data"))
}

// get_string extracts a string from symbol string table.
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

export function (f: &File).dwarf() -> (&dwarf::Data, Error) {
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
    let section_data = function(mutable s: &Section) -> ([byte], Error) {
        let (mutable b, err) = s.data()
        if err != nil and b.length() as uint32 < s.section_header.size {
            return (nil, err)
        }
        if 0 < s.section_header.virtual_size and s.section_header.virtual_size < s.section_header.size {
            b = b[..<s.section_header.virtual_size]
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

export struct ImportDirectory {
    export original_first_thunk: uint32,
    export time_date_stamp: uint32,
    export forwarder_chain: uint32,
    export name: uint32,
    export first_thunk: uint32,
    dll: string,
}

// File.imported_symbols returns the names of all symbols
// referred to by the binary f that are expected to be
// satisfied by other libraries at dynamic load time.
// It does not return weak symbols.
export function (f: &File).imported_symbols() -> ([string], Error) {
    if f.optional_header == nil {
        return (nil, nil)
    }
    let (_, pe64) = try_as<&OptionalHeader64>(f.optional_header)
    let mutable dd_length: uint32 = 0
    if pe64 {
        dd_length = (assert_as<&OptionalHeader64>(f.optional_header)).number_of_rva_and_sizes
    } else {
        dd_length = (assert_as<&OptionalHeader32>(f.optional_header)).number_of_rva_and_sizes
    }
    if dd_length < IMAGE_DIRECTORY_ENTRY_IMPORT + 1 {
        return (nil, nil)
    }
    let mutable idd = DataDirectory {}
    if pe64 {
        idd = (assert_as<&OptionalHeader64>(f.optional_header)).data_directory[IMAGE_DIRECTORY_ENTRY_IMPORT]
    } else {
        idd = (assert_as<&OptionalHeader32>(f.optional_header)).data_directory[IMAGE_DIRECTORY_ENTRY_IMPORT]
    }
    let mutable ds: &Section = nil
    ds = nil
    for s in f.sections {
        if s.section_header.offset == 0 {
            continue
        }
        if s.section_header.virtual_address <= idd.virtual_address and idd.virtual_address - s.section_header.virtual_address < s.section_header.virtual_size {
            ds = s
            break
        }
    }
    if ds == nil {
        return (nil, nil)
    }
    let (mutable d, err) = ds.data()
    if err != nil {
        return (nil, err)
    }
    let seek = idd.virtual_address - ds.section_header.virtual_address
    if seek >= d.length() as uint32 {
        return (nil, errors::new("optional header data directory virtual size doesn't fit within data seek"))
    }
    d = d[seek..]
    let mutable ida: [ImportDirectory] = nil
    while d.length() >= 20 {
        let mutable dt = ImportDirectory {}
        dt.original_first_thunk = binary::little_endian.uint32(d[0..<4])
        dt.time_date_stamp = binary::little_endian.uint32(d[4..<8])
        dt.forwarder_chain = binary::little_endian.uint32(d[8..<12])
        dt.name = binary::little_endian.uint32(d[12..<16])
        dt.first_thunk = binary::little_endian.uint32(d[16..<20])
        d = d[20..]
        if dt.original_first_thunk == 0 {
            break
        }
        ida = ida.appending(dt)
    }
    let (names, _) = ds.data()
    let mutable all: [string] = nil
    for dt in ida {
        (dt.dll, _) = get_string(names, (dt.name - ds.section_header.virtual_address) as integer)
        (d, _) = ds.data()
        let seek = dt.original_first_thunk - ds.section_header.virtual_address
        if seek >= d.length() as uint32 {
            return (nil, errors::new("import directory original first thunk doesn't fit within data seek"))
        }
        d = d[seek..]
        while d.length() > 0 {
            if pe64 {
                if d.length() < 8 {
                    return (nil, errors::new("thunk parsing needs at least 8-bytes"))
                }
                let va = binary::little_endian.uint64(d[0..<8])
                d = d[8..]
                if va == 0 {
                    break
                }
                if va & 0x8000000000000000 > 0 {
                } else {
                    let (fn, _) = get_string(names, ((va as uint32) - ds.section_header.virtual_address + 2) as integer)
                    all = all.appending(fn + ":" + dt.dll)
                }
            } else {
                if d.length() <= 4 {
                    return (nil, errors::new("thunk parsing needs at least 5-bytes"))
                }
                let va = binary::little_endian.uint32(d[0..<4])
                d = d[4..]
                if va == 0 {
                    break
                }
                if va & 0x80000000 > 0 {
                } else {
                    let (fn, _) = get_string(names, (va - ds.section_header.virtual_address + 2) as integer)
                    all = all.appending(fn + ":" + dt.dll)
                }
            }
        }
    }
    return (all, nil)
}

// File.imported_libraries returns the names of all libraries
// referred to by the binary f that are expected to be
// linked with the binary at dynamic link time.
export function (f: &File).imported_libraries() -> ([string], Error) {
    return (nil, nil)
}

// FormatError is unused.
// The type is retained for compatibility.
export struct FormatError {}

export function (e: &FormatError).error() -> string {
    return "unknown error"
}

// read_optional_header accepts an io.ReadSeeker pointing to optional header in the PE file
// and its size as seen in the file header.
// It parses the given size of bytes and returns optional header. It infers whether the
// bytes being parsed refer to 32 bit or 64 bit version of optional header.
function read_optional_header(r: io::ReadSeeker, sz: uint16) -> (any, Error) {
    if sz == 0 {
        return (nil, nil)
    }
    let mutable oh_magic: uint16 = 0
    let oh_magic_sz = binary::size(oh_magic)
    if sz < oh_magic_sz as uint16 {
        return (nil, fmt::errorf("optional header size is less than optional header magic size"))
    }
    let mutable err: Error = nil
    let read = function(data: any) -> boolean {
        err = binary::read(r, binary::little_endian, data)
        return err == nil
    }
    if not read(&oh_magic) {
        return (nil, fmt::errorf("failure to read optional header magic: %v", err))
    }
    when oh_magic is {
        0x10b => {
            let mutable oh32 = OptionalHeader32 {}
            let oh32_min_sz = binary::size(oh32) - binary::size(oh32.data_directory)
            if sz < oh32_min_sz as uint16 {
                return (nil, fmt::errorf("optional header size(%d) is less minimum size (%d) of PE32 optional header", sz, oh32_min_sz))
            }
            oh32.magic = oh_magic
            if not read(&oh32.major_linker_version) or not read(&oh32.minor_linker_version) or not read(&oh32.size_of_code) or not read(&oh32.size_of_initialized_data) or not read(&oh32.size_of_uninitialized_data) or not read(&oh32.address_of_entry_point) or not read(&oh32.base_of_code) or not read(&oh32.base_of_data) or not read(&oh32.image_base) or not read(&oh32.section_alignment) or not read(&oh32.file_alignment) or not read(&oh32.major_operating_system_version) or not read(&oh32.minor_operating_system_version) or not read(&oh32.major_image_version) or not read(&oh32.minor_image_version) or not read(&oh32.major_subsystem_version) or not read(&oh32.minor_subsystem_version) or not read(&oh32.win32_version_value) or not read(&oh32.size_of_image) or not read(&oh32.size_of_headers) or not read(&oh32.check_sum) or not read(&oh32.subsystem) or not read(&oh32.dll_characteristics) or not read(&oh32.size_of_stack_reserve) or not read(&oh32.size_of_stack_commit) or not read(&oh32.size_of_heap_reserve) or not read(&oh32.size_of_heap_commit) or not read(&oh32.loader_flags) or not read(&oh32.number_of_rva_and_sizes) {
                return (nil, fmt::errorf("failure to read PE32 optional header: %v", err))
            }
            let (dd, err) = read_data_directories(r, sz - (oh32_min_sz as uint16), oh32.number_of_rva_and_sizes)
            if err != nil {
                return (nil, err)
            }
            oh32.data_directory[..].copy_from(dd)
            return (&oh32, nil)
        }
        0x20b => {
            let mutable oh64 = OptionalHeader64 {}
            let oh64_min_sz = binary::size(oh64) - binary::size(oh64.data_directory)
            if sz < oh64_min_sz as uint16 {
                return (nil, fmt::errorf("optional header size(%d) is less minimum size (%d) for PE32+ optional header", sz, oh64_min_sz))
            }
            oh64.magic = oh_magic
            if not read(&oh64.major_linker_version) or not read(&oh64.minor_linker_version) or not read(&oh64.size_of_code) or not read(&oh64.size_of_initialized_data) or not read(&oh64.size_of_uninitialized_data) or not read(&oh64.address_of_entry_point) or not read(&oh64.base_of_code) or not read(&oh64.image_base) or not read(&oh64.section_alignment) or not read(&oh64.file_alignment) or not read(&oh64.major_operating_system_version) or not read(&oh64.minor_operating_system_version) or not read(&oh64.major_image_version) or not read(&oh64.minor_image_version) or not read(&oh64.major_subsystem_version) or not read(&oh64.minor_subsystem_version) or not read(&oh64.win32_version_value) or not read(&oh64.size_of_image) or not read(&oh64.size_of_headers) or not read(&oh64.check_sum) or not read(&oh64.subsystem) or not read(&oh64.dll_characteristics) or not read(&oh64.size_of_stack_reserve) or not read(&oh64.size_of_stack_commit) or not read(&oh64.size_of_heap_reserve) or not read(&oh64.size_of_heap_commit) or not read(&oh64.loader_flags) or not read(&oh64.number_of_rva_and_sizes) {
                return (nil, fmt::errorf("failure to read PE32+ optional header: %v", err))
            }
            let (dd, err) = read_data_directories(r, sz - (oh64_min_sz as uint16), oh64.number_of_rva_and_sizes)
            if err != nil {
                return (nil, err)
            }
            oh64.data_directory[..].copy_from(dd)
            return (&oh64, nil)
        }
        _ => {
            return (nil, fmt::errorf("optional header has unexpected Magic of 0x%x", oh_magic))
        }
    }
}

// read_data_directories accepts an io.ReadSeeker pointing to data directories in the PE file,
// its size and number of data directories as seen in optional header.
// It parses the given size of bytes and returns given number of data directories.
function read_data_directories(r: io::ReadSeeker, sz: uint16, n: uint32) -> ([DataDirectory], Error) {
    let dd_sz = binary::size(DataDirectory {}) as uint64
    if sz as uint64 != (n as uint64) * dd_sz {
        return (nil, fmt::errorf("size of data directories(%d) is inconsistent with number of data directories(%d)", sz, n))
    }
    let dd = ([DataDirectory])::with_length(n)
    {
        let err = binary::read(r, binary::little_endian, dd)
        if err != nil {
            return (nil, fmt::errorf("failure to read data directories: %v", err))
        }
    }
    return (dd, nil)
}

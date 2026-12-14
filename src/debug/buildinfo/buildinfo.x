// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package buildinfo provides access to information embedded in a Go binary
// about how it was built. This includes the Go toolchain version, and the
// set of modules used (for binaries built in module mode).
//
// Build information is available for the currently running binary in
// runtime/debug.ReadBuildInfo.

// Translated from go1.27.5 src/debug/buildinfo/buildinfo.go
module buildinfo

import bytes
import debug.elf
import debug.macho
import debug.pe
import debug.plan9obj
import encoding.binary
import errors
import fmt
import internal.saferio
import internal.xcoff
import io
import io.fs
import os
import runtime.debug
import unsafe as _

// Type alias for build info. We cannot move the types here, since
// runtime/debug would need to import this package, which would make it
// a much larger dependency.
export alias BuildInfo = debug::BuildInfo

//go:linkname err_unrecognized_format debug/buildinfo.errUnrecognizedFormat
// err_unrecognized_format is returned when a given executable file doesn't
// appear to be in a known format, or it breaks the rules of that format,
// or when there are I/O errors reading the file.
let err_unrecognized_format = errors::new("unrecognized file format")

// err_not_go_exe is returned when a given executable file is valid but does
// not contain Go build information.
// errNotGoExe should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/quay/claircore
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname err_not_go_exe debug/buildinfo.errNotGoExe
let err_not_go_exe = errors::new("not a Go executable")

//go:linkname build_info_magic debug/buildinfo.buildInfoMagic
// The build info blob left by the linker is identified by a 32-byte header,
// consisting of buildInfoMagic (14 bytes), followed by version-dependent
// fields.
let build_info_magic = "\xff Go buildinf:" as [byte]

const BUILD_INFO_ALIGN = 16

const BUILD_INFO_HEADER_SIZE = 32

//go:linkname read_file debug/buildinfo.ReadFile
// read_file returns build information embedded in a Go binary
// file at the given path. Most information is only available for binaries built
// with module support.
export function read_file(name: string) -> (&BuildInfo, Error) {
    let mutable err: Error = nil
    defer function() {
        {
            let (_, ok) = errors::as_type<&fs::PathError>(err)
            if ok {
                err = fmt::errorf("could not read Go build info: %w", err)
            } else if err != nil {
                err = fmt::errorf("could not read Go build info from %s: %w", name, err)
            }
        }
    }()
    let mutable f: &os::File = nil
    (f, err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return read(f)
}

//go:linkname read debug/buildinfo.Read
// read returns build information embedded in a Go binary file
// accessed through the given ReaderAt. Most information is only available for
// binaries built with module support.
export function read(r: io::ReaderAt) -> (&BuildInfo, Error) {
    let (vers, mod, mutable err) = read_raw_build_info(r)
    if err != nil {
        return (nil, err)
    }
    let mutable bi: &debug::BuildInfo = nil
    (bi, err) = debug::parse_build_info(mod)
    if err != nil {
        return (nil, err)
    }
    bi.go_version = vers
    return (bi, nil)
}

interface Exe {
    function data_start() -> (uint64, uint64)
    function data_reader(addr: uint64) -> (io::ReaderAt, Error)
}

//go:linkname read_raw_build_info debug/buildinfo.readRawBuildInfo
// read_raw_build_info extracts the Go toolchain version and module information
// strings from a Go binary. On success, vers should be non-empty. mod
// is empty if the binary was not built with modules enabled.
function read_raw_build_info(r: io::ReaderAt) -> (string, string, Error) {
    let mutable vers: string = ""
    let mutable mod: string = ""
    let mutable err: Error = nil
    let ident = ([byte])::with_length(16)
    {
        let (n, err) = r.read_at(ident, 0)
        if n < ident.length() or err != nil {
            return ("", "", err_unrecognized_format)
        }
    }
    let mutable x: Exe = nil
    when {
        bytes::has_prefix(ident, "\x7FELF" as [byte]) => {
            let (f, err) = elf::new_file(r)
            if err != nil {
                return ("", "", err_unrecognized_format)
            }
            x = &ElfExe { f: f }
        }
        bytes::has_prefix(ident, "MZ" as [byte]) => {
            let (f, err) = pe::new_file(r)
            if err != nil {
                return ("", "", err_unrecognized_format)
            }
            x = &PeExe { f: f }
        }
        bytes::has_prefix(ident, "\xFE\xED\xFA" as [byte]) or bytes::has_prefix(ident[1..], "\xFA\xED\xFE" as [byte]) => {
            let (f, err) = macho::new_file(r)
            if err != nil {
                return ("", "", err_unrecognized_format)
            }
            x = &MachoExe { f: f }
        }
        bytes::has_prefix(ident, "\xCA\xFE\xBA\xBE" as [byte]) or bytes::has_prefix(ident, "\xCA\xFE\xBA\xBF" as [byte]) => {
            let (f, err) = macho::new_fat_file(r)
            if err != nil or f.arches.length() == 0 {
                return ("", "", err_unrecognized_format)
            }
            x = &MachoExe { f: f.arches[0].file }
        }
        bytes::has_prefix(ident, [0x01, 0xDF]) or bytes::has_prefix(ident, [0x01, 0xF7]) => {
            let (f, err) = xcoff::new_file(r)
            if err != nil {
                return ("", "", err_unrecognized_format)
            }
            x = &XcoffExe { f: f }
        }
        has_plan9_magic(ident) => {
            let (f, err) = plan9obj::new_file(r)
            if err != nil {
                return ("", "", err_unrecognized_format)
            }
            x = &Plan9objExe { f: f }
        }
        _ => {
            return ("", "", err_unrecognized_format)
        }
    }
    let (data_addr, data_size) = x.data_start()
    if data_size == 0 {
        return ("", "", err_not_go_exe)
    }
    let mutable addr: uint64 = 0
    (addr, err) = search_magic(x, data_addr, data_size)
    if err != nil {
        return ("", "", err)
    }
    let mutable header: [byte] = nil
    (header, err) = read_data(x, addr, BUILD_INFO_HEADER_SIZE)
    if err == io::eof {
        return ("", "", err_not_go_exe)
    } else if err != nil {
        return ("", "", err)
    }
    if header.length() < BUILD_INFO_HEADER_SIZE {
        return ("", "", err_not_go_exe)
    }
    const PTR_SIZE_OFFSET = 14
    const FLAGS_OFFSET = 15
    const VERS_PTR_OFFSET = 16
    const FLAGS_ENDIAN_MASK = 0x1
    const FLAGS_ENDIAN_LITTLE = 0x0
    const FLAGS_ENDIAN_BIG = 0x1
    const FLAGS_VERSION_MASK = 0x2
    const FLAGS_VERSION_PTR = 0x0
    const FLAGS_VERSION_INL = 0x2
    let flags = header[FLAGS_OFFSET]
    if flags & FLAGS_VERSION_MASK == FLAGS_VERSION_INL {
        (vers, addr, err) = decode_string(x, addr + BUILD_INFO_HEADER_SIZE)
        if err != nil {
            return ("", "", err)
        }
        (mod, _, err) = decode_string(x, addr)
        if err != nil {
            return ("", "", err)
        }
    } else {
        let ptr_size = header[PTR_SIZE_OFFSET] as integer
        let big_endian = flags & FLAGS_ENDIAN_MASK == FLAGS_ENDIAN_BIG
        let mutable bo: binary::ByteOrder = nil
        if big_endian {
            bo = binary::big_endian
        } else {
            bo = binary::little_endian
        }
        let mutable read_ptr: ([byte]) -> uint64 = nil
        if ptr_size == 4 {
            read_ptr = function(b: [byte]) -> uint64 {
                return bo.uint32(b) as uint64
            }
        } else if ptr_size == 8 {
            read_ptr = bo.uint64
        } else {
            return ("", "", err_not_go_exe)
        }
        vers = read_string(x, ptr_size, read_ptr, read_ptr(header[VERS_PTR_OFFSET..]))
        mod = read_string(x, ptr_size, read_ptr, read_ptr(header[VERS_PTR_OFFSET + ptr_size..]))
    }
    if vers == "" {
        return ("", "", err_not_go_exe)
    }
    if mod.length() >= 33 and mod[mod.length() - 17] == '\n' {
        mod = mod[16..<mod.length() - 16]
    } else {
        mod = ""
    }
    return (vers, mod, nil)
}

//go:linkname has_plan9_magic debug/buildinfo.hasPlan9Magic
function has_plan9_magic(magic: [byte]) -> boolean {
    if magic.length() >= 4 {
        let m = binary::big_endian.uint32(magic)
        when m is {
            plan9obj::MAGIC386 | plan9obj::MAGIC_AMD64 | plan9obj::MAGIC_ARM => {
                return true
            }
        }
    }
    return false
}

//go:linkname decode_string debug/buildinfo.decodeString
function decode_string(x: Exe, mutable addr: uint64) -> (string, uint64, Error) {
    let (mutable b, mutable err) = read_data(x, addr, binary::MAX_VARINT_LEN64)
    if err == io::eof {
        return ("", 0, err_not_go_exe)
    } else if err != nil {
        return ("", 0, err)
    }
    let (length, n) = binary::uvarint(b)
    if n <= 0 {
        return ("", 0, err_not_go_exe)
    }
    addr += n as uint64
    (b, err) = read_data(x, addr, length)
    if err == io::eof {
        return ("", 0, err_not_go_exe)
    } else if err == io::err_unexpected_eof {
        return ("", 0, err_not_go_exe)
    } else if err != nil {
        return ("", 0, err)
    }
    if b.length() as uint64 < length {
        return ("", 0, err_not_go_exe)
    }
    return (b as string, addr + length, nil)
}

//go:linkname read_string debug/buildinfo.readString
// read_string returns the string at address addr in the executable x.
function read_string(x: Exe, ptr_size: integer, read_ptr: ([byte]) -> uint64, addr: uint64) -> string {
    let (hdr, mutable err) = read_data(x, addr, (2 * ptr_size) as uint64)
    if err != nil or hdr.length() < 2 * ptr_size {
        return ""
    }
    let data_addr = read_ptr(hdr)
    let data_len = read_ptr(hdr[ptr_size..])
    let mutable data: [byte] = nil
    (data, err) = read_data(x, data_addr, data_len)
    if err != nil or data.length() as uint64 < data_len {
        return ""
    }
    return data as string
}

const SEARCH_CHUNK_SIZE = 1 << 20

//go:linkname search_magic debug/buildinfo.searchMagic
// search_magic returns the aligned first instance of buildInfoMagic in the data
// range [addr, addr+size). Returns false if not found.
function search_magic(x: Exe, mutable start: uint64, size: uint64) -> (uint64, Error) {
    let end = start + size
    if end < start {
        return (0, err_unrecognized_format)
    }
    start = (start + BUILD_INFO_ALIGN - 1) & ~((BUILD_INFO_ALIGN - 1) as uint64)
    if start >= end {
        return (0, err_not_go_exe)
    }
    let mutable buf: [byte] = nil
    while start < end {
        let remaining = end - start
        let mutable chunk_size = SEARCH_CHUNK_SIZE as uint64
        if chunk_size > remaining {
            chunk_size = remaining
        }
        if buf == nil {
            buf = ([byte])::with_length(chunk_size)
        } else {
            buf = buf[..<chunk_size]
            buf.clear()
        }
        let (n, err) = read_data_into(x, start, buf)
        if err == io::eof {
            return (0, err_not_go_exe)
        } else if err != nil {
            return (0, err)
        }
        let mutable data = buf[..<n]
        while data.length() > 0 {
            let i = bytes::index(data, build_info_magic)
            if i < 0 {
                break
            }
            if remaining - (i as uint64) < BUILD_INFO_HEADER_SIZE {
                return (0, err_not_go_exe)
            }
            if i % BUILD_INFO_ALIGN != 0 {
                let next = (i + BUILD_INFO_ALIGN - 1) & ~(BUILD_INFO_ALIGN - 1)
                if next > data.length() {
                    return (0, err_not_go_exe)
                }
                data = data[next..]
                continue
            }
            return (start + (i as uint64), nil)
        }
        start += chunk_size
    }
    return (0, err_not_go_exe)
}

//go:linkname read_data debug/buildinfo.readData
function read_data(x: Exe, addr: uint64, size: uint64) -> ([byte], Error) {
    let (r, mutable err) = x.data_reader(addr)
    if err != nil {
        return (nil, err)
    }
    let mutable b: [byte] = nil
    (b, err) = saferio::read_data_at(r, size, 0)
    if b.length() > 0 and err == io::eof {
        err = nil
    }
    return (b, err)
}

//go:linkname read_data_into debug/buildinfo.readDataInto
function read_data_into(x: Exe, addr: uint64, b: [byte]) -> (integer, Error) {
    let (r, mutable err) = x.data_reader(addr)
    if err != nil {
        return (0, err)
    }
    let mutable n: integer = 0
    (n, err) = r.read_at(b, 0)
    if n > 0 and err == io::eof {
        err = nil
    }
    return (n, err)
}

// ElfExe is the ELF implementation of the exe interface.
struct ElfExe {
    f: &elf::File,
}

export function (x: &ElfExe).data_reader(addr: uint64) -> (io::ReaderAt, Error) {
    for prog in x.f.progs {
        if prog.prog_header.vaddr <= addr and addr <= prog.prog_header.vaddr + prog.prog_header.filesz - 1 {
            let remaining = prog.prog_header.vaddr + prog.prog_header.filesz - addr
            return (io::new_section_reader(prog, (addr - prog.prog_header.vaddr) as int64, remaining as int64), nil)
        }
    }
    return (nil, err_unrecognized_format)
}

export function (x: &ElfExe).data_start() -> (uint64, uint64) {
    for s in x.f.sections {
        if s.section_header.name == ".go.buildinfo" {
            return (s.section_header.addr, s.section_header.size)
        }
    }
    return (0, 0)
}

// PeExe is the PE (Windows Portable Executable) implementation of the exe interface.
struct PeExe {
    f: &pe::File,
}

function (x: &PeExe).image_base() -> uint64 {
    when x.f.optional_header is {
        &pe::OptionalHeader32 as oh => {
            return oh.image_base as uint64
        }
        &pe::OptionalHeader64 as oh => {
            return oh.image_base
        }
    }
    return 0
}

export function (mutable x: &PeExe).data_reader(mutable addr: uint64) -> (io::ReaderAt, Error) {
    addr -= x.image_base()
    for sect in x.f.sections {
        if sect.section_header.virtual_address as uint64 <= addr and addr <= (sect.section_header.virtual_address + sect.section_header.size - 1) as uint64 {
            let remaining = ((sect.section_header.virtual_address + sect.section_header.size) as uint64) - addr
            return (io::new_section_reader(sect, (addr - (sect.section_header.virtual_address as uint64)) as int64, remaining as int64), nil)
        }
    }
    return (nil, err_unrecognized_format)
}

export function (mutable x: &PeExe).data_start() -> (uint64, uint64) {
    const IMAGE_SCN_CNT_CODE = 0x00000020
    const IMAGE_SCN_CNT_INITIALIZED_DATA = 0x00000040
    const IMAGE_SCN_CNT_UNINITIALIZED_DATA = 0x00000080
    const IMAGE_SCN_MEM_EXECUTE = 0x20000000
    const IMAGE_SCN_MEM_READ = 0x40000000
    const IMAGE_SCN_MEM_WRITE = 0x80000000
    const IMAGE_SCN_MEM_DISCARDABLE = 0x2000000
    const IMAGE_SCN_LNK_NRELOC_OVFL = 0x1000000
    const IMAGE_SCN_ALIGN_32_BYTES = 0x600000
    for sect in x.f.sections {
        if sect.section_header.virtual_address != 0 and sect.section_header.size != 0 and sect.section_header.characteristics & ~(IMAGE_SCN_ALIGN_32_BYTES as uint32) == IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE {
            return ((sect.section_header.virtual_address as uint64) + x.image_base(), sect.section_header.virtual_size as uint64)
        }
    }
    return (0, 0)
}

// MachoExe is the Mach-O (Apple macOS/iOS) implementation of the exe interface.
struct MachoExe {
    f: &macho::File,
}

export function (x: &MachoExe).data_reader(addr: uint64) -> (io::ReaderAt, Error) {
    for load in x.f.loads {
        let (seg, ok) = try_as<&macho::Segment>(load)
        if not ok {
            continue
        }
        if seg.segment_header.addr <= addr and addr <= seg.segment_header.addr + seg.segment_header.filesz - 1 {
            if seg.segment_header.name == "__PAGEZERO" {
                continue
            }
            let remaining = seg.segment_header.addr + seg.segment_header.filesz - addr
            return (io::new_section_reader(seg, (addr - seg.segment_header.addr) as int64, remaining as int64), nil)
        }
    }
    return (nil, err_unrecognized_format)
}

export function (x: &MachoExe).data_start() -> (uint64, uint64) {
    for sec in x.f.sections {
        if sec.section_header.name == "__go_buildinfo" {
            return (sec.section_header.addr, sec.section_header.size)
        }
    }
    return (0, 0)
}

// XcoffExe is the XCOFF (AIX eXtended COFF) implementation of the exe interface.
struct XcoffExe {
    f: &xcoff::File,
}

export function (x: &XcoffExe).data_reader(addr: uint64) -> (io::ReaderAt, Error) {
    for sect in x.f.sections {
        if sect.section_header.virtual_address <= addr and addr <= sect.section_header.virtual_address + sect.section_header.size - 1 {
            let remaining = sect.section_header.virtual_address + sect.section_header.size - addr
            return (io::new_section_reader(sect, (addr - sect.section_header.virtual_address) as int64, remaining as int64), nil)
        }
    }
    return (nil, errors::new("address not mapped"))
}

export function (mutable x: &XcoffExe).data_start() -> (uint64, uint64) {
    {
        let s = x.f.section_by_type(xcoff::STYP_DATA)
        if s != nil {
            return (s.section_header.virtual_address, s.section_header.size)
        }
    }
    return (0, 0)
}

// Plan9objExe is the Plan 9 a.out implementation of the exe interface.
struct Plan9objExe {
    f: &plan9obj::File,
}

export function (mutable x: &Plan9objExe).data_start() -> (uint64, uint64) {
    {
        let s = x.f.section("data")
        if s != nil {
            return (s.section_header.offset as uint64, s.section_header.size as uint64)
        }
    }
    return (0, 0)
}

export function (x: &Plan9objExe).data_reader(addr: uint64) -> (io::ReaderAt, Error) {
    for sect in x.f.sections {
        if sect.section_header.offset as uint64 <= addr and addr <= (sect.section_header.offset + sect.section_header.size - 1) as uint64 {
            let remaining = ((sect.section_header.offset + sect.section_header.size) as uint64) - addr
            return (io::new_section_reader(sect, (addr - (sect.section_header.offset as uint64)) as int64, remaining as int64), nil)
        }
    }
    return (nil, errors::new("address not mapped"))
}

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/buildid/buildid.go
module buildid

import bytes
import debug.elf
import fmt
import internal.xcoff
import io
import io.fs
import os
import strconv
import strings

let err_build_id_malformed = fmt::errorf("malformed object file")

let bang_arch = "!<arch>" as [byte]

let pkgdef = "__.PKGDEF" as [byte]

let goobject = "go object " as [byte]

let buildid = "build id " as [byte]

// read_file reads the build ID from an archive or executable file.
export function read_file(name: string) -> (string, Error) {
    let mutable err: Error = nil
    let mutable f: &os::File = nil
    (f, err) = os::open(name)
    if err != nil {
        return ("", err)
    }
    defer f.close()
    let buf = ([byte])::with_length(8)
    {
        let (_, err) = f.read_at(buf, 0)
        if err != nil {
            return ("", err)
        }
    }
    if buf as string != "!<arch>\n" {
        if buf as string == "<bigaf>\n" {
            return read_gccgo_big_archive(name, f)
        }
        return read_binary(name, f)
    }
    let mutable data = ([byte])::with_length(1024)
    let mutable n: integer = 0
    (n, err) = io::read_full(f, data)
    if err != nil and n == 0 {
        return ("", err)
    }
    let try_gccgo = function() -> (string, Error) {
        return read_gccgo_archive(name, f)
    }
    {
        let mutable i = 0
        loop {
            let j = bytes::index_byte(data, '\n')
            if j < 0 {
                return try_gccgo()
            }
            let line = data[..<j]
            data = data[j + 1..]
            when i is {
                0 => {
                    if not bytes::equal(line, bang_arch) {
                        return try_gccgo()
                    }
                }
                1 => {
                    if not bytes::has_prefix(line, pkgdef) {
                        return try_gccgo()
                    }
                }
                2 => {
                    if not bytes::has_prefix(line, goobject) {
                        return try_gccgo()
                    }
                }
                3 => {
                    if not bytes::has_prefix(line, buildid) {
                        return ("", nil)
                    }
                    let (id, err) = strconv::unquote(line[buildid.length()..] as string)
                    if err != nil {
                        return try_gccgo()
                    }
                    return (id, nil)
                }
            }
            i += 1
        }
    }
}

// read_gccgo_archive tries to parse the archive as a standard Unix
// archive file, and fetch the build ID from the _buildid.o entry.
// The _buildid.o entry is written by (*Builder).gccgoBuildIDELFFile
// in cmd/go/internal/work/exec.go.
function read_gccgo_archive(name: string, mutable f: &os::File) -> (string, Error) {
    let bad = function() -> (string, Error) {
        return ("", &fs::PathError { op: "parse", path: name, err: err_build_id_malformed })
    }
    let mutable off = 8 as int64
    loop {
        {
            let (_, err) = f.seek(off, io::SEEK_START)
            if err != nil {
                return ("", err)
            }
        }
        let hdr: [byte; 60] = ([byte; 60])::zero()
        {
            let (_, err) = io::read_full(f, hdr[..])
            if err != nil {
                if err == io::eof {
                    return ("", nil)
                }
                return ("", err)
            }
        }
        off += 60
        let size_str = strings::trim_space(hdr[48..<58] as string)
        let (size, err) = strconv::parse_int(size_str, 0, 64)
        if err != nil {
            return bad()
        }
        let name = strings::trim_space(hdr[..<16] as string)
        if name == "_buildid.o/" {
            let sr = io::new_section_reader(f, off, size)
            let (mutable e, mutable err) = elf::new_file(sr)
            if err != nil {
                return bad()
            }
            let mutable s = e.section(".go.buildid")
            if s == nil {
                return bad()
            }
            let mutable data: [byte] = nil
            (data, err) = s.data()
            if err != nil {
                return bad()
            }
            return (data as string, nil)
        }
        off += size
        if off & 1 != 0 {
            off += 1
        }
    }
}

// read_gccgo_big_archive tries to parse the archive as an AIX big
// archive file, and fetch the build ID from the _buildid.o entry.
// The _buildid.o entry is written by (*Builder).gccgoBuildIDXCOFFFile
// in cmd/go/internal/work/exec.go.
function read_gccgo_big_archive(name: string, mutable f: &os::File) -> (string, Error) {
    let bad = function() -> (string, Error) {
        return ("", &fs::PathError { op: "parse", path: name, err: err_build_id_malformed })
    }
    {
        let (_, err) = f.seek(0, io::SEEK_START)
        if err != nil {
            return ("", err)
        }
    }
    let flhdr: [byte; 128] = ([byte; 128])::zero()
    {
        let (_, err) = io::read_full(f, flhdr[..])
        if err != nil {
            return ("", err)
        }
    }
    let mutable off_str = strings::trim_space(flhdr[68..<88] as string)
    let (mutable off, err) = strconv::parse_int(off_str, 10, 64)
    if err != nil {
        return bad()
    }
    loop {
        if off == 0 {
            return ("", nil)
        }
        {
            let (_, err) = f.seek(off, io::SEEK_START)
            if err != nil {
                return ("", err)
            }
        }
        let hdr: [byte; 112] = ([byte; 112])::zero()
        {
            let (_, err) = io::read_full(f, hdr[..])
            if err != nil {
                return ("", err)
            }
        }
        let nam_len_str = strings::trim_space(hdr[108..<112] as string)
        let (nam_len, mutable err) = strconv::parse_int(nam_len_str, 10, 32)
        if err != nil {
            return bad()
        }
        if nam_len == 10 {
            let nam: [byte; 10] = ([byte; 10])::zero()
            {
                let (_, err) = io::read_full(f, nam[..])
                if err != nil {
                    return ("", err)
                }
            }
            if nam[..] as string == "_buildid.o" {
                let size_str = strings::trim_space(hdr[0..<20] as string)
                let (size, mutable err) = strconv::parse_int(size_str, 10, 64)
                if err != nil {
                    return bad()
                }
                off += (hdr.length() as int64) + nam_len + 2
                if off & 1 != 0 {
                    off += 1
                }
                let sr = io::new_section_reader(f, off, size)
                let mutable x: &xcoff::File = nil
                (x, err) = xcoff::new_file(sr)
                if err != nil {
                    return bad()
                }
                let data = x.c_sect(".go.buildid")
                if data == nil {
                    return bad()
                }
                return (data as string, nil)
            }
        }
        off_str = strings::trim_space(hdr[20..<40] as string)
        (off, err) = strconv::parse_int(off_str, 10, 64)
        if err != nil {
            return bad()
        }
    }
}

let go_build_prefix = "\xff Go build ID: \"" as [byte]

let go_build_end = "\"\n \xff" as [byte]

let elf_prefix = "\x7fELF" as [byte]

let macho_prefixes: [[byte]] = [[0xfe, 0xed, 0xfa, 0xce], [0xfe, 0xed, 0xfa, 0xcf], [0xce, 0xfa, 0xed, 0xfe], [0xcf, 0xfa, 0xed, 0xfe]]

let read_size = 32 * 1024

// read_binary reads the build ID from a binary.
// ELF binaries store the build ID in a proper PT_NOTE section.
// Other binary formats are not so flexible. For those, the linker
// stores the build ID as non-instruction bytes at the very beginning
// of the text segment, which should appear near the beginning
// of the file. This is clumsy but fairly portable. Custom locations
// can be added for other binary types as needed, like we did for ELF.
function read_binary(name: string, f: &os::File) -> (string, Error) {
    let mutable err: Error = nil
    let data = ([byte])::with_length(read_size)
    (_, err) = io::read_full(f, data)
    if err == io::err_unexpected_eof {
        err = nil
    }
    if err != nil {
        return ("", err)
    }
    if bytes::has_prefix(data, elf_prefix) {
        return read_elf(name, f, data)
    }
    for m in macho_prefixes {
        if bytes::has_prefix(data, m) {
            return read_macho(name, f, data)
        }
    }
    return read_raw(name, data)
}

// read_raw finds the raw build ID stored in text segment data.
function read_raw(name: string, data: [byte]) -> (string, Error) {
    let mutable id: string = ""
    let mutable err: Error = nil
    let i = bytes::index(data, go_build_prefix)
    if i < 0 {
        return ("", nil)
    }
    let j = bytes::index(data[i + go_build_prefix.length()..], go_build_end)
    if j < 0 {
        return ("", &fs::PathError { op: "parse", path: name, err: err_build_id_malformed })
    }
    let quoted = data[i + go_build_prefix.length() - 1..<i + go_build_prefix.length() + j + 1]
    (id, err) = strconv::unquote(quoted as string)
    if err != nil {
        return ("", &fs::PathError { op: "parse", path: name, err: err_build_id_malformed })
    }
    return (id, nil)
}

// hash_to_string converts the hash h to a string to be recorded
// in package archives and binaries as part of the build ID.
// We use the first 120 bits of the hash (5 chunks of 24 bits each) and encode
// it in base64, resulting in a 20-byte string. Because this is only used for
// detecting the need to rebuild installed files (not for lookups
// in the object file cache), 120 bits are sufficient to drive the
// probability of a false "do not need to rebuild" decision to effectively zero.
// We embed two different hashes in archives and four in binaries,
// so cutting to 20 bytes is a significant savings when build IDs are displayed.
// (20*4+3 = 83 bytes compared to 64*4+3 = 259 bytes for the
// more straightforward option of printing the entire h in base64).
export function hash_to_string(h: [byte; 32]) -> string {
    const B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    const CHUNKS = 5
    let mutable dst: [byte; CHUNKS * 4] = ([byte; 20])::zero()
    {
        let mutable i = 0
        while i < CHUNKS {
            let v = ((h[3 * i] as uint32) << 16) | ((h[3 * i + 1] as uint32) << 8) | (h[3 * i + 2] as uint32)
            dst[4 * i + 0] = B64[(v >> 18) & 0x3F]
            dst[4 * i + 1] = B64[(v >> 12) & 0x3F]
            dst[4 * i + 2] = B64[(v >> 6) & 0x3F]
            dst[4 * i + 3] = B64[v & 0x3F]
            i += 1
        }
    }
    return dst[..] as string
}

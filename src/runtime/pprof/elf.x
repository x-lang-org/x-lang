// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/elf.go
module pprof

import encoding.binary
import errors
import fmt
import os
import unsafe as _

//go:linkname err_bad_elf runtime/pprof.errBadELF
let err_bad_elf = errors::new("malformed ELF binary")

//go:linkname err_no_build_id runtime/pprof.errNoBuildID
let err_no_build_id = errors::new("no NT_GNU_BUILD_ID found in ELF binary")

//go:linkname elf_build_id runtime/pprof.elfBuildID
// elf_build_id returns the GNU build ID of the named ELF binary,
// without introducing a dependency on debug/elf and its dependencies.
function elf_build_id(file: string) -> (string, Error) {
    let buf = ([byte])::with_length(256)
    let (mutable f, err) = os::open(file)
    if err != nil {
        return ("", err)
    }
    defer f.close()
    {
        let (_, err) = f.read_at(buf[..<64], 0)
        if err != nil {
            return ("", err)
        }
    }
    if buf[0] != 0x7F or buf[1] != 'E' or buf[2] != 'L' or buf[3] != 'F' {
        return ("", err_bad_elf)
    }
    let mutable byte_order: binary::ByteOrder = nil
    when buf[5] is {
        1 => {
            byte_order = binary::little_endian
        }
        2 => {
            byte_order = binary::big_endian
        }
        _ => {
            return ("", err_bad_elf)
        }
    }
    let mutable shnum: integer = 0
    let mutable shoff: int64 = 0
    let mutable shentsize: int64 = 0
    when buf[4] is {
        1 => {
            shoff = byte_order.uint32(buf[32..]) as int64
            shentsize = byte_order.uint16(buf[46..]) as int64
            if shentsize != 40 {
                return ("", err_bad_elf)
            }
            shnum = byte_order.uint16(buf[48..]) as integer
        }
        2 => {
            shoff = byte_order.uint64(buf[40..]) as int64
            shentsize = byte_order.uint16(buf[58..]) as int64
            if shentsize != 64 {
                return ("", err_bad_elf)
            }
            shnum = byte_order.uint16(buf[60..]) as integer
        }
        _ => {
            return ("", err_bad_elf)
        }
    }
    {
        let mutable i = 0
        while i < shnum {
            {
                let (_, err) = f.read_at(buf[..<shentsize], shoff + (i as int64) * shentsize)
                if err != nil {
                    return ("", err)
                }
            }
            {
                let typ = byte_order.uint32(buf[4..])
                if typ != 7 {
                    i += 1
                    continue
                }
            }
            let mutable off: int64 = 0
            let mutable size: int64 = 0
            if shentsize == 40 {
                off = byte_order.uint32(buf[16..]) as int64
                size = byte_order.uint32(buf[20..]) as int64
            } else {
                off = byte_order.uint64(buf[24..]) as int64
                size = byte_order.uint64(buf[32..]) as int64
            }
            size += off
            while off < size {
                {
                    let (_, err) = f.read_at(buf[..<16], off)
                    if err != nil {
                        return ("", err)
                    }
                }
                let name_size = byte_order.uint32(buf[0..]) as integer
                let desc_size = byte_order.uint32(buf[4..]) as integer
                let note_type = byte_order.uint32(buf[8..]) as integer
                let desc_off = off + ((12 + ((name_size + 3) & ~3)) as int64)
                off = desc_off + (((desc_size + 3) & ~3) as int64)
                if name_size != 4 or note_type != 3 or buf[12] != 'G' or buf[13] != 'N' or buf[14] != 'U' or buf[15] != '\x00' {
                    continue
                }
                if desc_size > buf.length() {
                    return ("", err_bad_elf)
                }
                {
                    let (_, err) = f.read_at(buf[..<desc_size], desc_off)
                    if err != nil {
                        return ("", err)
                    }
                }
                return (fmt::sprintf("%x", buf[..<desc_size]), nil)
            }
            i += 1
        }
    }
    return ("", err_no_build_id)
}

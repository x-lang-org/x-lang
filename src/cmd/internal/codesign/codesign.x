// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package codesign provides basic functionalities for
// ad-hoc code signing of Mach-O files.
//
// This is not a general tool for code-signing. It is made
// specifically for the Go toolchain. It uses the same
// ad-hoc signing algorithm as the Darwin linker.

// Translated from go1.27.5 src/cmd/internal/codesign/codesign.go
module codesign

import bytes
import crypto.sha256
import debug.macho
import encoding.binary
import io
import cmd.internal.hash

const PAGE_SIZE_BITS = 12

const PAGE_SIZE = 1 << PAGE_SIZE_BITS

export const LC_CODE_SIGNATURE = 0x1d

export const CSMAGIC_REQUIREMENT = 0xfade0c00

export const CSMAGIC_REQUIREMENTS = 0xfade0c01

export const CSMAGIC_CODEDIRECTORY = 0xfade0c02

export const CSMAGIC_EMBEDDED_SIGNATURE = 0xfade0cc0

export const CSMAGIC_DETACHED_SIGNATURE = 0xfade0cc1

export const CSSLOT_CODEDIRECTORY = 0

export const CS_HASHTYPE_SHA1 = 1

export const CS_HASHTYPE_SHA256 = 2

export const CS_HASHTYPE_SHA256_TRUNCATED = 3

export const CS_HASHTYPE_SHA384 = 4

export const CS_EXECSEG_MAIN_BINARY = 0x1

export const CS_EXECSEG_ALLOW_UNSIGNED = 0x10

export const CS_EXECSEG_DEBUGGER = 0x20

export const CS_EXECSEG_JIT = 0x40

export const CS_EXECSEG_SKIP_LV = 0x80

export const CS_EXECSEG_CAN_LOAD_CDHASH = 0x100

export const CS_EXECSEG_CAN_EXEC_CDHASH = 0x200

export struct Blob {
    typ: uint32,
    offset: uint32,
}

function (b: &Blob).put(mutable out: [byte]) -> [byte] {
    out = put32be(out, b.typ)
    out = put32be(out, b.offset)
    return out
}

const BLOB_SIZE = 2 * 4

export struct SuperBlob {
    magic: uint32,
    length: uint32,
    count: uint32,
}

function (s: &SuperBlob).put(mutable out: [byte]) -> [byte] {
    out = put32be(out, s.magic)
    out = put32be(out, s.length)
    out = put32be(out, s.count)
    return out
}

const SUPER_BLOB_SIZE = 3 * 4

export struct CodeDirectory {
    magic: uint32,
    length: uint32,
    version: uint32,
    flags: uint32,
    hash_offset: uint32,
    ident_offset: uint32,
    n_special_slots: uint32,
    n_code_slots: uint32,
    code_limit: uint32,
    hash_size: uint8,
    hash_type: uint8,
    pad1: uint8,
    page_size: uint8,
    pad2: uint32,
    scatter_offset: uint32,
    team_offset: uint32,
    pad3: uint32,
    code_limit64: uint64,
    exec_seg_base: uint64,
    exec_seg_limit: uint64,
    exec_seg_flags: uint64,
}

function (c: &CodeDirectory).put(mutable out: [byte]) -> [byte] {
    out = put32be(out, c.magic)
    out = put32be(out, c.length)
    out = put32be(out, c.version)
    out = put32be(out, c.flags)
    out = put32be(out, c.hash_offset)
    out = put32be(out, c.ident_offset)
    out = put32be(out, c.n_special_slots)
    out = put32be(out, c.n_code_slots)
    out = put32be(out, c.code_limit)
    out = put8(out, c.hash_size)
    out = put8(out, c.hash_type)
    out = put8(out, c.pad1)
    out = put8(out, c.page_size)
    out = put32be(out, c.pad2)
    out = put32be(out, c.scatter_offset)
    out = put32be(out, c.team_offset)
    out = put32be(out, c.pad3)
    out = put64be(out, c.code_limit64)
    out = put64be(out, c.exec_seg_base)
    out = put64be(out, c.exec_seg_limit)
    out = put64be(out, c.exec_seg_flags)
    return out
}

const CODE_DIRECTORY_SIZE = 13 * 4 + 4 + 4 * 8

// CodeSigCmd is Mach-O LC_CODE_SIGNATURE load command.
export struct CodeSigCmd {
    export cmd: uint32,
    export cmdsize: uint32,
    export dataoff: uint32,
    export datasize: uint32,
}

export function find_code_sig_cmd(f: &macho::File) -> (CodeSigCmd, boolean) {
    let get32 = f.byte_order.uint32
    for l in f.loads {
        let data = l.raw()
        let cmd = get32(data)
        if cmd == LC_CODE_SIGNATURE {
            return (CodeSigCmd { cmd: cmd, cmdsize: get32(data[4..]), dataoff: get32(data[8..]), datasize: get32(data[12..]) }, true)
        }
    }
    return (CodeSigCmd {}, false)
}

function put32be(b: [byte], x: uint32) -> [byte] {
    binary::big_endian.put_uint32(b, x)
    return b[4..]
}

function put64be(b: [byte], x: uint64) -> [byte] {
    binary::big_endian.put_uint64(b, x)
    return b[8..]
}

function put8(mutable b: [byte], x: uint8) -> [byte] {
    b[0] = x
    return b[1..]
}

function puts(b: [byte], s: [byte]) -> [byte] {
    let n = b.copy_from(s)
    return b[n..]
}

// size computes the size of the code signature.
// id is the identifier used for signing (a field in CodeDirectory blob, which
// has no significance in ad-hoc signing).
export function size(code_size: int64, id: string) -> int64 {
    let nhashes = (code_size + PAGE_SIZE - 1) / PAGE_SIZE
    let id_off = CODE_DIRECTORY_SIZE as int64
    let hash_off = id_off + ((id.length() + 1) as int64)
    let cdir_sz = hash_off + nhashes * hash::SIZE32
    return ((SUPER_BLOB_SIZE + BLOB_SIZE) as int64) + cdir_sz
}

// sign generates an ad-hoc code signature and writes it to out.
// out must have length at least Size(codeSize, id).
// data is the file content without the signature, of size codeSize.
// textOff and textSize is the file offset and size of the text segment.
// isMain is true if this is a main executable.
// id is the identifier used for signing (a field in CodeDirectory blob, which
// has no significance in ad-hoc signing).
export function sign(out: [byte], data: io::Reader, id: string, code_size: int64, text_off: int64, text_size: int64, is_main: boolean) {
    let nhashes = (code_size + PAGE_SIZE - 1) / PAGE_SIZE
    let id_off = CODE_DIRECTORY_SIZE as int64
    let hash_off = id_off + ((id.length() + 1) as int64)
    let sz = size(code_size, id)
    let mutable sb = SuperBlob { magic: CSMAGIC_EMBEDDED_SIGNATURE, length: sz as uint32, count: 1 }
    let mutable blob = Blob { typ: CSSLOT_CODEDIRECTORY, offset: SUPER_BLOB_SIZE + BLOB_SIZE }
    let mutable cdir = CodeDirectory {
        magic: CSMAGIC_CODEDIRECTORY,
        length: (sz as uint32) - (SUPER_BLOB_SIZE + BLOB_SIZE),
        version: 0x20400,
        flags: 0x20002,
        hash_offset: hash_off as uint32,
        ident_offset: id_off as uint32,
        n_code_slots: nhashes as uint32,
        code_limit: code_size as uint32,
        hash_size: hash::SIZE32,
        hash_type: CS_HASHTYPE_SHA256,
        page_size: PAGE_SIZE_BITS as uint8,
        exec_seg_base: text_off as uint64,
        exec_seg_limit: text_size as uint64,
    }
    if is_main {
        cdir.exec_seg_flags = CS_EXECSEG_MAIN_BINARY
    }
    let mutable outp = out
    outp = sb.put(outp)
    outp = blob.put(outp)
    outp = cdir.put(outp)
    outp = puts(outp, (id + "\000") as [byte])
    let (mutable datab, is_bytes) = try_as<&bytes::Buffer>(data)
    let buf: [byte; PAGE_SIZE] = ([byte; 4096])::zero()
    let mutable p = 0
    while p < code_size as integer {
        let mutable chunk: [byte] = nil
        if is_bytes {
            chunk = datab.next(PAGE_SIZE)
            if chunk.length() == 0 {
                break
            }
        } else {
            let (n, err) = io::read_full(data, buf[..])
            if err == io::eof {
                break
            }
            if err != nil and err != io::err_unexpected_eof {
                panic(err)
            }
            chunk = buf[..<n]
        }
        let mutable n = chunk.length()
        if p + n > code_size as integer {
            n = (code_size as integer) - p
            chunk = chunk[..<n]
        }
        p += n
        let b = sha256::sum256(chunk)
        outp = puts(outp, b[..])
    }
}

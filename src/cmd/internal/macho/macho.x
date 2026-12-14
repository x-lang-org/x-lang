// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package macho provides functionalities to handle Mach-O
// beyond the debug/macho package, for the toolchain.

// Translated from go1.27.5 src/cmd/internal/macho/macho.go
module macho

import debug.macho
import encoding.binary
import io
import unsafe

export const LC_SEGMENT = 0x1

export const LC_SYMTAB = 0x2

export const LC_SYMSEG = 0x3

export const LC_THREAD = 0x4

export const LC_UNIXTHREAD = 0x5

export const LC_LOADFVMLIB = 0x6

export const LC_IDFVMLIB = 0x7

export const LC_IDENT = 0x8

export const LC_FVMFILE = 0x9

export const LC_PREPAGE = 0xa

export const LC_DYSYMTAB = 0xb

export const LC_LOAD_DYLIB = 0xc

export const LC_ID_DYLIB = 0xd

export const LC_LOAD_DYLINKER = 0xe

export const LC_ID_DYLINKER = 0xf

export const LC_PREBOUND_DYLIB = 0x10

export const LC_ROUTINES = 0x11

export const LC_SUB_FRAMEWORK = 0x12

export const LC_SUB_UMBRELLA = 0x13

export const LC_SUB_CLIENT = 0x14

export const LC_SUB_LIBRARY = 0x15

export const LC_TWOLEVEL_HINTS = 0x16

export const LC_PREBIND_CKSUM = 0x17

export const LC_LOAD_WEAK_DYLIB = 0x80000018

export const LC_SEGMENT_64 = 0x19

export const LC_ROUTINES_64 = 0x1a

export const LC_UUID = 0x1b

export const LC_RPATH = 0x8000001c

export const LC_CODE_SIGNATURE = 0x1d

export const LC_SEGMENT_SPLIT_INFO = 0x1e

export const LC_REEXPORT_DYLIB = 0x8000001f

export const LC_LAZY_LOAD_DYLIB = 0x20

export const LC_ENCRYPTION_INFO = 0x21

export const LC_DYLD_INFO = 0x22

export const LC_DYLD_INFO_ONLY = 0x80000022

export const LC_LOAD_UPWARD_DYLIB = 0x80000023

export const LC_VERSION_MIN_MACOSX = 0x24

export const LC_VERSION_MIN_IPHONEOS = 0x25

export const LC_FUNCTION_STARTS = 0x26

export const LC_DYLD_ENVIRONMENT = 0x27

export const LC_MAIN = 0x80000028

export const LC_DATA_IN_CODE = 0x29

export const LC_SOURCE_VERSION = 0x2A

export const LC_DYLIB_CODE_SIGN_DRS = 0x2B

export const LC_ENCRYPTION_INFO_64 = 0x2C

export const LC_LINKER_OPTION = 0x2D

export const LC_LINKER_OPTIMIZATION_HINT = 0x2E

export const LC_VERSION_MIN_TVOS = 0x2F

export const LC_VERSION_MIN_WATCHOS = 0x30

export const LC_VERSION_NOTE = 0x31

export const LC_BUILD_VERSION = 0x32

export const LC_DYLD_EXPORTS_TRIE = 0x80000033

export const LC_DYLD_CHAINED_FIXUPS = 0x80000034

// LoadCmd is macho.LoadCmd with its length, which is also
// the load command header in the Mach-O file.
export struct LoadCmd {
    export cmd: macho::LoadCmd,
    export len: uint32,
}

export struct LoadCmdReader {
    offset_field: int64,
    next_field: int64,
    f: io::ReadSeeker,
    order: binary::ByteOrder,
}

export function new_load_cmd_reader(f: io::ReadSeeker, order: binary::ByteOrder, next_offset: int64) -> LoadCmdReader {
    return LoadCmdReader { next_field: next_offset, f: f, order: order }
}

export function (mutable r: &LoadCmdReader).next() -> (LoadCmd, Error) {
    let mutable cmd = LoadCmd {}
    r.offset_field = r.next_field
    {
        let (_, err) = r.f.seek(r.offset_field, 0)
        if err != nil {
            return (cmd, err)
        }
    }
    {
        let err = binary::read(r.f, r.order, &cmd)
        if err != nil {
            return (cmd, err)
        }
    }
    r.next_field = r.offset_field + (cmd.len as int64)
    return (cmd, nil)
}

export function (r: LoadCmdReader).read_at(offset: int64, data: any) -> Error {
    {
        let (_, err) = r.f.seek(r.offset_field + offset, 0)
        if err != nil {
            return err
        }
    }
    return binary::read(r.f, r.order, data)
}

export function (r: LoadCmdReader).offset() -> int64 {
    return r.offset_field
}

export struct LoadCmdUpdater {
    export load_cmd_reader: LoadCmdReader,
}

export function (self_recv: &LoadCmdUpdater).next() -> (LoadCmd, Error) {
    return self_recv.load_cmd_reader.next()
}

export function (self_recv: LoadCmdUpdater).offset() -> int64 {
    return self_recv.load_cmd_reader.offset()
}

export function (self_recv: LoadCmdUpdater).read_at(offset: int64, data: any) -> Error {
    return self_recv.load_cmd_reader.read_at(offset, data)
}

export function new_load_cmd_updater(f: io::ReadWriteSeeker, order: binary::ByteOrder, next_offset: int64) -> LoadCmdUpdater {
    return LoadCmdUpdater { load_cmd_reader: new_load_cmd_reader(f, order, next_offset) }
}

export function (u: LoadCmdUpdater).write_at(offset: int64, data: any) -> Error {
    {
        let (_, err) = u.load_cmd_reader.f.seek(u.load_cmd_reader.offset_field + offset, 0)
        if err != nil {
            return err
        }
    }
    return binary::write(assert_as<io::Writer>(u.load_cmd_reader.f), u.load_cmd_reader.order, data)
}

export function file_header_size(f: &macho::File) -> int64 {
    let mutable offset = unsafe::sizeof(f.file_header) as int64
    {
        let is64bit = f.file_header.magic == macho::MAGIC64
        if is64bit {
            offset += 4
        }
    }
    return offset
}

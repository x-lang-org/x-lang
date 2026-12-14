// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/reparse_windows.go
module windows

import syscall
import unsafe

export const FSCTL_SET_REPARSE_POINT = 0x000900A4

export const IO_REPARSE_TAG_MOUNT_POINT = 0xA0000003

export const IO_REPARSE_TAG_DEDUP = 0x80000013

export const IO_REPARSE_TAG_AF_UNIX = 0x80000023

export const SYMLINK_FLAG_RELATIVE = 1

export struct REPARSE_DATA_BUFFER {
    export reparse_tag: uint32,
    export reparse_data_length: uint16,
    export reserved: uint16,
    export dummyunionname: byte,
}

// REPARSE_DATA_BUFFER_HEADER is a common part of REPARSE_DATA_BUFFER structure.
export struct REPARSE_DATA_BUFFER_HEADER {
    export reparse_tag: uint32,
    export reparse_data_length: uint16,
    export reserved: uint16,
}

export struct SymbolicLinkReparseBuffer {
    export substitute_name_offset: uint16,
    export substitute_name_length: uint16,
    export print_name_offset: uint16,
    export print_name_length: uint16,
    export flags: uint32,
    export path_buffer: [uint16; 1],
}

// SymbolicLinkReparseBuffer.path returns path stored in rb.
export function (mutable rb: &SymbolicLinkReparseBuffer).path() -> string {
    let n1 = rb.substitute_name_offset / 2
    let n2 = (rb.substitute_name_offset + rb.substitute_name_length) / 2
    return syscall::utf16_to_string(((&rb.path_buffer[0]) as unsafe::Pointer as &[uint16; 0xffff])[n1..<n2].clip())
}

export struct MountPointReparseBuffer {
    export substitute_name_offset: uint16,
    export substitute_name_length: uint16,
    export print_name_offset: uint16,
    export print_name_length: uint16,
    export path_buffer: [uint16; 1],
}

// MountPointReparseBuffer.path returns path stored in rb.
export function (mutable rb: &MountPointReparseBuffer).path() -> string {
    let n1 = rb.substitute_name_offset / 2
    let n2 = (rb.substitute_name_offset + rb.substitute_name_length) / 2
    return syscall::utf16_to_string(((&rb.path_buffer[0]) as unsafe::Pointer as &[uint16; 0xffff])[n1..<n2].clip())
}

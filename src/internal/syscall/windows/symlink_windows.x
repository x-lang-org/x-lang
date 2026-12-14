// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/symlink_windows.go
module windows

import syscall

export const ERROR_INVALID_PARAMETER: syscall::Errno = 87

export const FILE_SUPPORTS_OBJECT_IDS = 0x00010000

export const FILE_SUPPORTS_OPEN_BY_FILE_ID = 0x01000000

// symlink support for CreateSymbolicLink() starting with Windows 10 (1703, v10.0.14972)
export const SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE = 0x2

// FileInformationClass values
export const FILE_BASIC_INFO_inner = 0

export const FILE_STANDARD_INFO = 1

export const FILE_NAME_INFO = 2

export const FILE_DISPOSITION_INFO_inner = 4

export const FILE_STREAM_INFO = 7

export const FILE_COMPRESSION_INFO = 8

export const FILE_ATTRIBUTE_TAG_INFO_inner = 9

export const FILE_ID_BOTH_DIRECTORY_INFO = 0xa

export const FILE_ID_BOTH_DIRECTORY_RESTART_INFO = 0xb

export const FILE_REMOTE_PROTOCOL_INFO = 0xd

export const FILE_FULL_DIRECTORY_INFO = 0xe

export const FILE_FULL_DIRECTORY_RESTART_INFO = 0xf

export const FILE_STORAGE_INFO = 0x10

export const FILE_ALIGNMENT_INFO = 0x11

export const FILE_ID_INFO = 0x12

export const FILE_ID_EXTD_DIRECTORY_INFO = 0x13

export const FILE_ID_EXTD_DIRECTORY_RESTART_INFO = 0x14

export struct FILE_ATTRIBUTE_TAG_INFO {
    export file_attributes: uint32,
    export reparse_tag: uint32,
}

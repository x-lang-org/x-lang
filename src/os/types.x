// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/types.go
module os

import io.fs
import syscall
import unsafe as _

//go:linkname getpagesize os.Getpagesize
// getpagesize returns the underlying system's memory page size.
export function getpagesize() -> integer {
    return syscall::getpagesize()
}

// File represents an open file descriptor.
// The methods of File are safe for concurrent use.
export struct File {
    file: &File_inner,
}

// A FileInfo describes a file and is returned by `stat` and `lstat`.
export alias FileInfo = fs::FileInfo

// A FileMode represents a file's mode and permission bits.
// The bits have the same definition on all systems, so that
// information about files can be moved from one system
// to another portably. Not all bits apply to all systems.
// The only required bit is `MODE_DIR` for directories.
export alias FileMode = fs::FileMode

// The single letters are the abbreviations
// used by the String method's formatting.
export const MODE_DIR = fs::MODE_DIR

export const MODE_APPEND = fs::MODE_APPEND

export const MODE_EXCLUSIVE = fs::MODE_EXCLUSIVE

export const MODE_TEMPORARY = fs::MODE_TEMPORARY

export const MODE_SYMLINK = fs::MODE_SYMLINK

export const MODE_DEVICE = fs::MODE_DEVICE

export const MODE_NAMED_PIPE = fs::MODE_NAMED_PIPE

export const MODE_SOCKET = fs::MODE_SOCKET

export const MODE_SETUID = fs::MODE_SETUID

export const MODE_SETGID = fs::MODE_SETGID

export const MODE_CHAR_DEVICE = fs::MODE_CHAR_DEVICE

export const MODE_STICKY = fs::MODE_STICKY

export const MODE_IRREGULAR = fs::MODE_IRREGULAR

// Mask for the type bits. For regular files, none will be set.
export const MODE_TYPE = fs::MODE_TYPE

export const MODE_PERM = fs::MODE_PERM

export function (fs: &FileStat).name() -> string {
    return fs.name_field
}

export function (mutable fs: &FileStat).is_dir() -> boolean {
    return fs.mode().is_dir()
}

//go:linkname same_file os.SameFile
// same_file reports whether fi1 and fi2 describe the same file.
// For example, on Unix this means that the device and inode fields
// of the two underlying structures are identical; on other systems
// the decision may be based on the path names.
// SameFile only applies to results returned by this package's `stat`.
// It returns false in other cases.
export function same_file(fi1: FileInfo, fi2: FileInfo) -> boolean {
    let (fs1, ok1) = try_as<&FileStat>(fi1)
    let (fs2, ok2) = try_as<&FileStat>(fi2)
    if not ok1 or not ok2 {
        return false
    }
    return same_file_inner(fs1, fs2)
}

// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fs defines basic interfaces to a file system.
// A file system can be provided by the host operating system
// but also by other packages.
//
// # Path Names
//
// The interfaces in this package all operate on the same
// path name syntax, regardless of the host operating system.
//
// Path names are UTF-8-encoded,
// unrooted, slash-separated sequences of path elements, like “x/y/z”.
// Path names must not contain an element that is “.” or “..” or the empty string,
// except for the special case that the name "." may be used for the root directory.
// Paths must not start or end with a slash: “/x” and “x/” are invalid.
//
// # Testing
//
// See the [testing/fstest] package for support with testing
// implementations of file systems.

// Translated from go1.27.5 src/io/fs/fs.go
module fs

import internal.oserror
import time
import unicode.utf8

// An FS provides access to a hierarchical file system.
// The FS interface is the minimum implementation required of the file system.
// A file system may implement additional interfaces,
// such as `ReadFileFS`, to provide additional or optimized functionality.
// [testing/fstest.TestFS] may be used to test implementations of an FS for
// correctness.
export interface FS {
    function open(name: string) -> (File, Error)
}

// valid_path reports whether the given path name
// is valid for use in a call to Open.
// Note that paths are slash-separated on all systems, even Windows.
// Paths containing other characters such as backslash and colon
// are accepted as valid, but those characters must never be
// interpreted by an `FS` implementation as path element separators.
// See the [Path Names] section for more details.
// [Path Names]: https://pkg.go.dev/io/fs#hdr-Path_Names
export function valid_path(mutable name: string) -> boolean {
    if not utf8::valid_string(name) {
        return false
    }
    if name == "." {
        return true
    }
    loop {
        let mutable i = 0
        while i < name.length() and name[i] != '/' {
            i += 1
        }
        let elem = name[..<i]
        if elem == "" or elem == "." or elem == ".." {
            return false
        }
        if i == name.length() {
            return true
        }
        name = name[i + 1..]
    }
}

// A File provides access to a single file.
// The File interface is the minimum implementation required of the file.
// Directory files should also implement `ReadDirFile`.
// A file may implement `io::ReaderAt` or `io::Seeker` as optimizations.
export interface File {
    function stat() -> (FileInfo, Error)
    function read(_: [byte]) -> (integer, Error)
    function close() -> Error
}

// A DirEntry is an entry read from a directory
// (using the `read_dir` function or a `ReadDirFile`'s ReadDir method).
export interface DirEntry {
    function name() -> string
    function is_dir() -> boolean
    function type() -> FileMode
    function info() -> (FileInfo, Error)
}

// A ReadDirFile is a directory file whose entries can be read with the ReadDir method.
// Every directory file should implement this interface.
// (It is permissible for any file to implement this interface,
// but if so ReadDir should return an error for non-directories.)
export interface ReadDirFile extends File {
    function read_dir(n: integer) -> ([DirEntry], Error)
}

export let err_invalid = err_invalid_inner()

export let err_permission = err_permission_inner()

export let err_exist = err_exist_inner()

export let err_not_exist = err_not_exist_inner()

// err_closed is returned when operations are attempted on a file that
// has already been closed, including when Close is called more than once.
export let err_closed = err_closed_inner()

function err_invalid_inner() -> Error {
    return oserror::err_invalid
}

function err_permission_inner() -> Error {
    return oserror::err_permission
}

function err_exist_inner() -> Error {
    return oserror::err_exist
}

function err_not_exist_inner() -> Error {
    return oserror::err_not_exist
}

function err_closed_inner() -> Error {
    return oserror::err_closed
}

// A FileInfo describes a file and is returned by `stat`.
export interface FileInfo {
    function name() -> string
    function size() -> int64
    function mode() -> FileMode
    function mod_time() -> time::Time
    function is_dir() -> boolean
    function sys() -> any
}

// A FileMode represents a file's mode and permission bits.
// The bits have the same definition on all systems, so that
// information about files can be moved from one system
// to another portably. Not all bits apply to all systems.
// The only required bit is `MODE_DIR` for directories.
export type FileMode = uint32

// The single letters are the abbreviations
// used by the String method's formatting.
export const MODE_DIR: FileMode = 2147483648

export const MODE_APPEND: FileMode = 1073741824

export const MODE_EXCLUSIVE: FileMode = 536870912

export const MODE_TEMPORARY: FileMode = 268435456

export const MODE_SYMLINK: FileMode = 134217728

export const MODE_DEVICE: FileMode = 67108864

export const MODE_NAMED_PIPE: FileMode = 33554432

export const MODE_SOCKET: FileMode = 16777216

export const MODE_SETUID: FileMode = 8388608

export const MODE_SETGID: FileMode = 4194304

export const MODE_CHAR_DEVICE: FileMode = 2097152

export const MODE_STICKY: FileMode = 1048576

export const MODE_IRREGULAR: FileMode = 524288

// Mask for the type bits. For regular files, none will be set.
export const MODE_TYPE = MODE_DIR | MODE_SYMLINK | MODE_NAMED_PIPE | MODE_SOCKET | MODE_DEVICE | MODE_CHAR_DEVICE | MODE_IRREGULAR

export const MODE_PERM: FileMode = 0o777

export function (m: FileMode).string() -> string {
    const STR = "dalTLDpSugct?"
    let mutable buf: [byte; 32] = ([byte; 32])::zero()
    let mutable w = 0
    for (i, c) in STR {
        if m & (1 << ((32 - 1 - i) as uint)) != 0 {
            buf[w] = c as byte
            w += 1
        }
    }
    if w == 0 {
        buf[w] = '-'
        w += 1
    }
    const RWX = "rwxrwxrwx"
    for (i, c) in RWX {
        if m & (1 << ((9 - 1 - i) as uint)) != 0 {
            buf[w] = c as byte
        } else {
            buf[w] = '-'
        }
        w += 1
    }
    return buf[..<w] as string
}

// FileMode.is_dir reports whether m describes a directory.
// That is, it tests for the `MODE_DIR` bit being set in m.
export function (m: FileMode).is_dir() -> boolean {
    return m & MODE_DIR != 0
}

// FileMode.is_regular reports whether m describes a regular file.
// That is, it tests that no mode type bits are set.
export function (m: FileMode).is_regular() -> boolean {
    return m & MODE_TYPE == 0
}

// FileMode.perm returns the Unix permission bits in m (m & `MODE_PERM`).
export function (m: FileMode).perm() -> FileMode {
    return m & MODE_PERM
}

// FileMode.type returns type bits in m (m & `MODE_TYPE`).
export function (m: FileMode).type() -> FileMode {
    return m & MODE_TYPE
}

// PathError records an error and the operation and file path that caused it.
export struct PathError {
    export op: string,
    export path: string,
    export err: Error,
}

export function (e: &PathError).error() -> string {
    return e.op + " " + e.path + ": " + e.err.error()
}

export function (e: &PathError).unwrap() -> Error {
    return e.err
}

// PathError.timeout reports whether this error represents a timeout.
export function (e: &PathError).timeout() -> boolean {
    let (t, ok) = try_as<interface { function timeout() -> boolean }>(e.err)
    return ok and t.timeout()
}

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ioutil implements some I/O utility functions.
//
// Deprecated: As of Go 1.16, the same functionality is now provided
// by package [io] or package [os], and those implementations
// should be preferred in new code.
// See the specific function documentation for details.

// Translated from go1.27.5 src/io/ioutil/ioutil.go
module ioutil

import io
import io.fs
import os
import slices
import strings

// read_all reads from r until an error or EOF and returns the data it read.
// A successful call returns err == nil, not err == EOF. Because ReadAll is
// defined to read from src until EOF, it does not treat an EOF from Read
// as an error to be reported.
// Deprecated: As of Go 1.16, this function simply calls `io::read_all`.
//go:fix inline
export function read_all(r: io::Reader) -> ([byte], Error) {
    return io::read_all(r)
}

// read_file reads the file named by filename and returns the contents.
// A successful call returns err == nil, not err == EOF. Because ReadFile
// reads the whole file, it does not treat an EOF from Read as an error
// to be reported.
// Deprecated: As of Go 1.16, this function simply calls `os::read_file`.
//go:fix inline
export function read_file(filename: string) -> ([byte], Error) {
    return os::read_file(filename)
}

// write_file writes data to a file named by filename.
// If the file does not exist, WriteFile creates it with permissions perm
// (before umask); otherwise WriteFile truncates it before writing, without changing permissions.
// Deprecated: As of Go 1.16, this function simply calls `os::write_file`.
//go:fix inline
export function write_file(filename: string, data: [byte], perm: fs::FileMode) -> Error {
    return os::write_file(filename, data, perm)
}

// read_dir reads the directory named by dirname and returns
// a list of fs.FileInfo for the directory's contents,
// sorted by filename. If an error occurs reading the directory,
// ReadDir returns no directory entries along with the error.
// Deprecated: As of Go 1.16, `os::read_dir` is a more efficient and correct choice:
// it returns a list of `fs::DirEntry` instead of `fs::FileInfo`,
// and it returns partial results in the case of an error
// midway through reading a directory.
// If you must continue obtaining a list of `fs::FileInfo`, you still can:
// entries, err := os.ReadDir(dirname)
// if err != nil { ... }
// infos := make([]fs.FileInfo, 0, entries.length())
// for _, entry := range entries {
// info, err := entry.Info()
// if err != nil { ... }
// infos = append(infos, info)
// }
export function read_dir(dirname: string) -> ([fs::FileInfo], Error) {
    let (mutable f, mutable err) = os::open(dirname)
    if err != nil {
        return (nil, err)
    }
    let mutable list: [os::FileInfo] = nil
    (list, err) = f.readdir(-1)
    f.close()
    if err != nil {
        return (nil, err)
    }
    slices::sort_func(list, function(a: os::FileInfo, b: os::FileInfo) -> integer {
        return strings::compare(a.name(), b.name())
    })
    return (list, nil)
}

// nop_closer returns a ReadCloser with a no-op Close method wrapping
// the provided Reader r.
// Deprecated: As of Go 1.16, this function simply calls `io::nop_closer`.
//go:fix inline
export function nop_closer(r: io::Reader) -> io::ReadCloser {
    return io::nop_closer(r)
}

// discard is an io.Writer on which all Write calls succeed
// without doing anything.
// Deprecated: As of Go 1.16, this value is simply `io::discard`.
export let discard: io::Writer = io::discard

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package robustio wraps I/O functions that are prone to failure on Windows,
// transparently retrying errors up to an arbitrary timeout.
//
// Errors are classified heuristically and retries are bounded, so the functions
// in this package do not completely eliminate spurious errors. However, they do
// significantly reduce the rate of failure in practice.
//
// If so, the error will likely wrap one of:
// The functions in this package do not completely eliminate spurious errors,
// but substantially reduce their rate of occurrence in practice.

// Translated from go1.27.5 src/cmd/internal/robustio/robustio.go
module robustio

// rename is like os.Rename, but on Windows retries errors that may occur if the
// file is concurrently read or overwritten.
// (See golang.org/issue/31247 and golang.org/issue/32188.)
export function rename(oldpath: string, newpath: string) -> Error {
    return rename_inner(oldpath, newpath)
}

// read_file is like os.ReadFile, but on Windows retries errors that may
// occur if the file is concurrently replaced.
// (See golang.org/issue/31247 and golang.org/issue/32188.)
export function read_file(filename: string) -> ([byte], Error) {
    return read_file_inner(filename)
}

// remove_all is like os.RemoveAll, but on Windows retries errors that may occur
// if an executable file in the directory has recently been executed.
// (See golang.org/issue/19491.)
export function remove_all(path: string) -> Error {
    return remove_all_inner(path)
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/readlink.go
module fs

// ReadLinkFS is the interface implemented by a file system
// that supports reading symbolic links.
export interface ReadLinkFS extends FS {
    function read_link(name: string) -> (string, Error)
    function lstat(name: string) -> (FileInfo, Error)
}

// read_link returns the destination of the named symbolic link.
// If fsys does not implement `ReadLinkFS`, then ReadLink returns an error.
export function read_link(fsys: FS, name: string) -> (string, Error) {
    let (sym, ok) = try_as<ReadLinkFS>(fsys)
    if not ok {
        return ("", &PathError { op: "readlink", path: name, err: err_invalid })
    }
    return sym.read_link(name)
}

// lstat returns a `FileInfo` describing the named file.
// If the file is a symbolic link, the returned `FileInfo` describes the symbolic link.
// Lstat makes no attempt to follow the link.
// If fsys does not implement `ReadLinkFS`, then Lstat is identical to `stat`.
export function lstat(fsys: FS, name: string) -> (FileInfo, Error) {
    let (sym, ok) = try_as<ReadLinkFS>(fsys)
    if not ok {
        return stat(fsys, name)
    }
    return sym.lstat(name)
}

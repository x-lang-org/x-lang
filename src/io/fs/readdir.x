// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/readdir.go
module fs

import errors
import internal.bytealg
import slices

// ReadDirFS is the interface implemented by a file system
// that provides an optimized implementation of `read_dir`.
export interface ReadDirFS extends FS {
    function read_dir(name: string) -> ([DirEntry], Error)
}

// read_dir reads the named directory
// and returns a list of directory entries sorted by filename.
// If fsys implements `ReadDirFS`, ReadDir calls fsys.ReadDir.
// Otherwise ReadDir calls fsys.Open and uses ReadDir and Close
// on the returned `ReadDirFile`.
export function read_dir(fsys: FS, name: string) -> ([DirEntry], Error) {
    {
        let (fsys, ok) = try_as<ReadDirFS>(fsys)
        if ok {
            return fsys.read_dir(name)
        }
    }
    let (file, mutable err) = fsys.open(name)
    if err != nil {
        return (nil, err)
    }
    defer file.close()
    let (dir, ok) = try_as<ReadDirFile>(file)
    if not ok {
        return (nil, &PathError { op: "readdir", path: name, err: errors::new("not implemented") })
    }
    let mutable list: [DirEntry] = nil
    (list, err) = dir.read_dir(-1)
    slices::sort_func(list, function(a: DirEntry, b: DirEntry) -> integer {
        return bytealg::compare_string(a.name(), b.name())
    })
    return (list, err)
}

// DirInfo is a DirEntry based on a FileInfo.
struct DirInfo {
    file_info: FileInfo,
}

export function (di: DirInfo).is_dir() -> boolean {
    return di.file_info.is_dir()
}

export function (di: DirInfo).type() -> FileMode {
    return di.file_info.mode().type()
}

export function (di: DirInfo).info() -> (FileInfo, Error) {
    return (di.file_info, nil)
}

export function (di: DirInfo).name() -> string {
    return di.file_info.name()
}

export function (di: DirInfo).string() -> string {
    return format_dir_entry(di)
}

// file_info_to_dir_entry returns a `DirEntry` that returns information from info.
// If info is nil, FileInfoToDirEntry returns nil.
export function file_info_to_dir_entry(info: FileInfo) -> DirEntry {
    if info == nil {
        return nil
    }
    return DirInfo { file_info: info }
}

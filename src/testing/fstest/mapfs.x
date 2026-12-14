// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/fstest/mapfs.go
module fstest

import io
import io.fs
import path
import slices
import strings
import time

// A MapFS is a simple in-memory file system for use in tests,
// represented as a map from path names (arguments to Open)
// to information about the files, directories, or symbolic links they represent.
// The map need not include parent directories for files contained
// in the map; those will be synthesized if needed.
// But a directory can still be included by setting the `MapFile.mode`'s `fs::MODE_DIR` bit;
// this may be necessary for detailed control over the directory's `fs::FileInfo`
// or to create an empty directory.
// File system operations read directly from the map,
// so that the file system can be changed by editing the map as needed.
// An implication is that file system operations must not run concurrently
// with changes to the map, which would be a race.
// Another implication is that opening or reading a directory requires
// iterating over the entire map, so a MapFS should typically be used with not more
// than a few hundred entries or directory reads.
export type MapFS = {string: &MapFile}

// A MapFile describes a single file in a `MapFS`.
export struct MapFile {
    export data: [byte],
    export mode: fs::FileMode,
    export mod_time: time::Time,
    export sys: any,
}

// MapFS.open opens the named file after following any symbolic links.
export function (fsys: MapFS).open(name: string) -> (fs::File, Error) {
    if not fs::valid_path(name) {
        return (nil, &fs::PathError { op: "open", path: name, err: fs::err_not_exist })
    }
    let (real_name, ok) = fsys.resolve_symlinks(name)
    if not ok {
        return (nil, &fs::PathError { op: "open", path: name, err: fs::err_not_exist })
    }
    let mutable file = fsys[real_name]
    if file != nil and file.mode & fs::MODE_DIR == 0 {
        return (&OpenMapFile { path: name, map_file_info: MapFileInfo { name_field: path::base(name), f: file }, offset: 0 }, nil)
    }
    let mutable list: [MapFileInfo] = nil
    let mutable need = ({string: boolean})::new()
    if real_name == "." {
        for (fname, f) in fsys {
            let i = strings::index(fname, "/")
            if i < 0 {
                if fname != "." {
                    list = list.appending(MapFileInfo { name_field: fname, f: f })
                }
            } else {
                need[fname[..<i]] = true
            }
        }
    } else {
        let prefix = real_name + "/"
        for (fname, f) in fsys {
            if strings::has_prefix(fname, prefix) {
                let felem = fname[prefix.length()..]
                let i = strings::index(felem, "/")
                if i < 0 {
                    list = list.appending(MapFileInfo { name_field: felem, f: f })
                } else {
                    need[fname[prefix.length()..<prefix.length() + i]] = true
                }
            }
        }
        if file == nil and list == nil and need.length() == 0 {
            return (nil, &fs::PathError { op: "open", path: name, err: fs::err_not_exist })
        }
    }
    for fi in list {
        need.remove(fi.name_field)
    }
    for name in need.keys() {
        list = list.appending(MapFileInfo { name_field: name, f: &MapFile { mode: fs::MODE_DIR | 0o555 } })
    }
    slices::sort_func(list, function(a: MapFileInfo, b: MapFileInfo) -> integer {
        return strings::compare(a.name_field, b.name_field)
    })
    if file == nil {
        file = &MapFile { mode: fs::MODE_DIR | 0o555 }
    }
    let mutable elem: string = ""
    if name == "." {
        elem = "."
    } else {
        elem = name[strings::last_index(name, "/") + 1..]
    }
    return (&MapDir { path: name, map_file_info: MapFileInfo { name_field: elem, f: file }, entry: list, offset: 0 }, nil)
}

function (fsys: MapFS).resolve_symlinks(name: string) -> (string, boolean) {
    {
        let file = fsys[name]
        if file != nil and file.mode.type() == fs::MODE_SYMLINK {
            let target = file.data as string
            if path::is_abs(target) {
                return ("", false)
            }
            return fsys.resolve_symlinks(path::join(path::dir(name), target))
        }
    }
    {
        let mutable i = 0
        while i < name.length() {
            let j = strings::index(name[i..], "/")
            let mutable dir: string = ""
            if j < 0 {
                dir = name
                i = name.length()
            } else {
                dir = name[..<i + j]
                i += j
            }
            {
                let file = fsys[dir]
                if file != nil and file.mode.type() == fs::MODE_SYMLINK {
                    let target = file.data as string
                    if path::is_abs(target) {
                        return ("", false)
                    }
                    return fsys.resolve_symlinks(path::join(path::dir(dir), target) + name[i..])
                }
            }
            i += "/".length()
        }
    }
    return (name, fs::valid_path(name))
}

// MapFS.read_link returns the destination of the named symbolic link.
export function (fsys: MapFS).read_link(name: string) -> (string, Error) {
    let (info, err) = fsys.lstat_inner(name)
    if err != nil {
        return ("", &fs::PathError { op: "readlink", path: name, err: err })
    }
    if info.f.mode.type() != fs::MODE_SYMLINK {
        return ("", &fs::PathError { op: "readlink", path: name, err: fs::err_invalid })
    }
    return (info.f.data as string, nil)
}

// MapFS.lstat returns a FileInfo describing the named file.
// If the file is a symbolic link, the returned FileInfo describes the symbolic link.
// Lstat makes no attempt to follow the link.
export function (fsys: MapFS).lstat(name: string) -> (fs::FileInfo, Error) {
    let (info, err) = fsys.lstat_inner(name)
    if err != nil {
        return (nil, &fs::PathError { op: "lstat", path: name, err: err })
    }
    return (info, nil)
}

function (fsys: MapFS).lstat_inner(name: string) -> (&MapFileInfo, Error) {
    if not fs::valid_path(name) {
        return (nil, fs::err_not_exist)
    }
    let (real_dir, ok) = fsys.resolve_symlinks(path::dir(name))
    if not ok {
        return (nil, fs::err_not_exist)
    }
    let elem = path::base(name)
    let real_name = path::join(real_dir, elem)
    let file = fsys[real_name]
    if file != nil {
        return (&MapFileInfo { name_field: elem, f: file }, nil)
    }
    if real_name == "." {
        return (&MapFileInfo { name_field: elem, f: &MapFile { mode: fs::MODE_DIR | 0o555 } }, nil)
    }
    let prefix = real_name + "/"
    for fname in fsys.keys() {
        if strings::has_prefix(fname, prefix) {
            return (&MapFileInfo { name_field: elem, f: &MapFile { mode: fs::MODE_DIR | 0o555 } }, nil)
        }
    }
    return (nil, fs::err_not_exist)
}

// FsOnly is a wrapper that hides all but the fs.FS methods,
// to avoid an infinite recursion when implementing special
// methods in terms of helpers that would use them.
// (In general, implementing these methods using the package fs helpers
// is redundant and unnecessary, but having the methods may make
// MapFS exercise more code paths when used in tests.)
struct FsOnly {
    export fs: fs::FS,
}

export function (self_recv: FsOnly).open(name: string) -> (fs::File, Error) {
    return self_recv.fs.open(name)
}

export function (fsys: MapFS).read_file(name: string) -> ([byte], Error) {
    return fs::read_file(FsOnly { fs: fsys }, name)
}

export function (fsys: MapFS).stat(name: string) -> (fs::FileInfo, Error) {
    return fs::stat(FsOnly { fs: fsys }, name)
}

export function (fsys: MapFS).read_dir(name: string) -> ([fs::DirEntry], Error) {
    return fs::read_dir(FsOnly { fs: fsys }, name)
}

export function (fsys: MapFS).glob(pattern: string) -> ([string], Error) {
    return fs::glob(FsOnly { fs: fsys }, pattern)
}

struct NoSub {
    export map_fs: MapFS,
}

export function (self_recv: NoSub).glob(pattern: string) -> ([string], Error) {
    return self_recv.map_fs.glob(pattern)
}

export function (self_recv: NoSub).lstat(name: string) -> (fs::FileInfo, Error) {
    return self_recv.map_fs.lstat(name)
}

export function (self_recv: NoSub).open(name: string) -> (fs::File, Error) {
    return self_recv.map_fs.open(name)
}

export function (self_recv: NoSub).read_dir(name: string) -> ([fs::DirEntry], Error) {
    return self_recv.map_fs.read_dir(name)
}

export function (self_recv: NoSub).read_file(name: string) -> ([byte], Error) {
    return self_recv.map_fs.read_file(name)
}

export function (self_recv: NoSub).read_link(name: string) -> (string, Error) {
    return self_recv.map_fs.read_link(name)
}

export function (self_recv: NoSub).stat(name: string) -> (fs::FileInfo, Error) {
    return self_recv.map_fs.stat(name)
}

function (self_recv: NoSub).lstat_inner(name: string) -> (&MapFileInfo, Error) {
    return self_recv.map_fs.lstat_inner(name)
}

function (self_recv: NoSub).resolve_symlinks(name: string) -> (string, boolean) {
    return self_recv.map_fs.resolve_symlinks(name)
}

export function (NoSub).sub() {
}

export function (fsys: MapFS).sub(dir: string) -> (fs::FS, Error) {
    return fs::sub(NoSub { map_fs: fsys }, dir)
}

// A mapFileInfo implements fs.FileInfo and fs.DirEntry for a given map file.
struct MapFileInfo {
    name_field: string,
    f: &MapFile,
}

export function (i: &MapFileInfo).name() -> string {
    return path::base(i.name_field)
}

export function (i: &MapFileInfo).size() -> int64 {
    return i.f.data.length() as int64
}

export function (i: &MapFileInfo).mode() -> fs::FileMode {
    return i.f.mode
}

export function (i: &MapFileInfo).type() -> fs::FileMode {
    return i.f.mode.type()
}

export function (i: &MapFileInfo).mod_time() -> time::Time {
    return i.f.mod_time
}

export function (i: &MapFileInfo).is_dir() -> boolean {
    return i.f.mode & fs::MODE_DIR != 0
}

export function (i: &MapFileInfo).sys() -> any {
    return i.f.sys
}

export function (i: &MapFileInfo).info() -> (fs::FileInfo, Error) {
    return (i, nil)
}

export function (i: &MapFileInfo).string() -> string {
    return fs::format_file_info(i)
}

// An openMapFile is a regular (non-directory) fs.File open for reading.
struct OpenMapFile {
    path: string,
    map_file_info: MapFileInfo,
    offset: int64,
}

export function (self_recv: &OpenMapFile).info() -> (fs::FileInfo, Error) {
    return self_recv.map_file_info.info()
}

export function (self_recv: &OpenMapFile).is_dir() -> boolean {
    return self_recv.map_file_info.is_dir()
}

export function (self_recv: &OpenMapFile).mod_time() -> time::Time {
    return self_recv.map_file_info.mod_time()
}

export function (self_recv: &OpenMapFile).mode() -> fs::FileMode {
    return self_recv.map_file_info.mode()
}

export function (self_recv: &OpenMapFile).name() -> string {
    return self_recv.map_file_info.name()
}

export function (self_recv: &OpenMapFile).size() -> int64 {
    return self_recv.map_file_info.size()
}

export function (self_recv: &OpenMapFile).string() -> string {
    return self_recv.map_file_info.string()
}

export function (self_recv: &OpenMapFile).sys() -> any {
    return self_recv.map_file_info.sys()
}

export function (self_recv: &OpenMapFile).type() -> fs::FileMode {
    return self_recv.map_file_info.type()
}

export function (mutable f: &OpenMapFile).stat() -> (fs::FileInfo, Error) {
    return (&f.map_file_info, nil)
}

export function (f: &OpenMapFile).close() -> Error {
    return nil
}

export function (mutable f: &OpenMapFile).read(b: [byte]) -> (integer, Error) {
    if f.offset >= f.map_file_info.f.data.length() as int64 {
        return (0, io::eof)
    }
    if f.offset < 0 {
        return (0, &fs::PathError { op: "read", path: f.path, err: fs::err_invalid })
    }
    let n = b.copy_from(f.map_file_info.f.data[f.offset..])
    f.offset += n as int64
    return (n, nil)
}

export function (mutable f: &OpenMapFile).seek(mutable offset: int64, whence: integer) -> (int64, Error) {
    when whence is {
        0 => {
        }
        1 => {
            offset += f.offset
        }
        2 => {
            offset += f.map_file_info.f.data.length() as int64
        }
    }
    if offset < 0 or offset > f.map_file_info.f.data.length() as int64 {
        return (0, &fs::PathError { op: "seek", path: f.path, err: fs::err_invalid })
    }
    f.offset = offset
    return (offset, nil)
}

export function (f: &OpenMapFile).read_at(b: [byte], offset: int64) -> (integer, Error) {
    if offset < 0 or offset > f.map_file_info.f.data.length() as int64 {
        return (0, &fs::PathError { op: "read", path: f.path, err: fs::err_invalid })
    }
    let n = b.copy_from(f.map_file_info.f.data[offset..])
    if n < b.length() {
        return (n, io::eof)
    }
    return (n, nil)
}

// A mapDir is a directory fs.File (so also an fs.ReadDirFile) open for reading.
struct MapDir {
    path: string,
    map_file_info: MapFileInfo,
    entry: [MapFileInfo],
    offset: integer,
}

export function (self_recv: &MapDir).info() -> (fs::FileInfo, Error) {
    return self_recv.map_file_info.info()
}

export function (self_recv: &MapDir).is_dir() -> boolean {
    return self_recv.map_file_info.is_dir()
}

export function (self_recv: &MapDir).mod_time() -> time::Time {
    return self_recv.map_file_info.mod_time()
}

export function (self_recv: &MapDir).mode() -> fs::FileMode {
    return self_recv.map_file_info.mode()
}

export function (self_recv: &MapDir).name() -> string {
    return self_recv.map_file_info.name()
}

export function (self_recv: &MapDir).size() -> int64 {
    return self_recv.map_file_info.size()
}

export function (self_recv: &MapDir).string() -> string {
    return self_recv.map_file_info.string()
}

export function (self_recv: &MapDir).sys() -> any {
    return self_recv.map_file_info.sys()
}

export function (self_recv: &MapDir).type() -> fs::FileMode {
    return self_recv.map_file_info.type()
}

export function (mutable d: &MapDir).stat() -> (fs::FileInfo, Error) {
    return (&d.map_file_info, nil)
}

export function (d: &MapDir).close() -> Error {
    return nil
}

export function (d: &MapDir).read(b: [byte]) -> (integer, Error) {
    return (0, &fs::PathError { op: "read", path: d.path, err: fs::err_invalid })
}

export function (mutable d: &MapDir).read_dir(count: integer) -> ([fs::DirEntry], Error) {
    let mutable n = d.entry.length() - d.offset
    if n == 0 and count > 0 {
        return (nil, io::eof)
    }
    if count > 0 and n > count {
        n = count
    }
    let mutable list = ([fs::DirEntry])::with_length(n)
    for i in 0..<list.length() {
        list[i] = &d.entry[d.offset + i]
    }
    d.offset += n
    return (list, nil)
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/distpack/archive.go
module main

import io.fs
import log
import os
import path
import path.filepath
import sort
import strings
import time

// An Archive describes an archive to write: a collection of files.
// Directories are implied by the files and not explicitly listed.
export struct Archive {
    export files: [File],
}

// A File describes a single file to write to an archive.
export struct File {
    export name: string,
    export time: time::Time,
    export mode: fs::FileMode,
    export size: int64,
    export src: string,
}

// File.info returns a FileInfo about the file, for use with tar.FileInfoHeader
// and zip.FileInfoHeader.
export function (f: &File).info() -> fs::FileInfo {
    return FileInfo { f: f }
}

// A fileInfo is an implementation of fs.FileInfo describing a File.
struct FileInfo {
    f: &File,
}

export function (i: FileInfo).name() -> string {
    return path::base(i.f.name)
}

export function (i: FileInfo).mod_time() -> time::Time {
    return i.f.time
}

export function (i: FileInfo).mode() -> fs::FileMode {
    return i.f.mode
}

export function (i: FileInfo).is_dir() -> boolean {
    return i.f.mode & fs::MODE_DIR != 0
}

export function (i: FileInfo).size() -> int64 {
    return i.f.size
}

export function (i: FileInfo).sys() -> any {
    return nil
}

export function (i: FileInfo).string() -> string {
    return fs::format_file_info(i)
}

// new_archive returns a new Archive containing all the files in the directory dir.
// The archive can be amended afterward using methods like Add and Filter.
export function new_archive(dir: string) -> (&Archive, Error) {
    let mutable a = &Archive {}
    let err = fs::walk_dir(os::dir_fs(dir), ".", function(name: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil {
            return err
        }
        if d.is_dir() {
            return nil
        }
        let mutable info: fs::FileInfo = nil
        (info, err) = d.info()
        if err != nil {
            return err
        }
        a.add(name, filepath::join(dir, name), info)
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    a.sort()
    return (a, nil)
}

// Archive.add adds a file with the given name and info to the archive.
// The content of the file comes from the operating system file src.
// After a sequence of one or more calls to Add,
// the caller should invoke Sort to re-sort the archive's files.
export function (mutable a: &Archive).add(name: string, src: string, info: fs::FileInfo) {
    a.files = a.files.appending(File { name: name, time: info.mod_time(), mode: info.mode(), size: info.size(), src: src })
}

function name_less(x: string, y: string) -> boolean {
    {
        let mutable i = 0
        while i < x.length() and i < y.length() {
            if x[i] != y[i] {
                if x[i] == '/' {
                    return true
                }
                if y[i] == '/' {
                    return false
                }
                return x[i] < y[i]
            }
            i += 1
        }
    }
    return x.length() < y.length()
}

// Archive.sort sorts the files in the archive.
// It is only necessary to call Sort after calling Add or RenameGoMod.
// NewArchive returns a sorted archive, and the other methods
// preserve the sorting of the archive.
export function (a: &Archive).sort() {
    sort::slice(a.files, function(i: integer, j: integer) -> boolean {
        return name_less(a.files[i].name, a.files[j].name)
    })
}

// Archive.clone returns a copy of the Archive.
// Method calls like Add and Filter invoked on the copy do not affect the original,
// nor do calls on the original affect the copy.
export function (a: &Archive).clone() -> &Archive {
    let b = &Archive { files: ([File])::with_length(a.files.length()) }
    b.files.copy_from(a.files)
    return b
}

// Archive.add_prefix adds a prefix to all file names in the archive.
export function (mutable a: &Archive).add_prefix(prefix: string) {
    for i in 0..<a.files.length() {
        a.files[i].name = path::join(prefix, a.files[i].name)
    }
}

// Archive.filter removes files from the archive for which keep(name) returns false.
export function (mutable a: &Archive).filter(keep: (string) -> boolean) {
    let mutable files = a.files[..<0]
    for f in a.files {
        if keep(f.name) {
            files = files.appending(f)
        }
    }
    a.files = files
}

// Archive.set_mode changes the mode of every file in the archive
// to be mode(name, m), where m is the file's current mode.
export function (mutable a: &Archive).set_mode(mode: (string, fs::FileMode) -> fs::FileMode) {
    for i in 0..<a.files.length() {
        a.files[i].mode = mode(a.files[i].name, a.files[i].mode)
    }
}

// Archive.remove removes files matching any of the patterns from the archive.
// The patterns use the syntax of path.Match, with an extension of allowing
// a leading **/ or trailing /**, which match any number of path elements
// (including no path elements) before or after the main match.
export function (mutable a: &Archive).remove(patterns: [string]...) {
    a.filter(function(name: string) -> boolean {
        for pattern in patterns {
            let (match, err) = amatch(pattern, name)
            if err != nil {
                log::fatalf("archive remove: %v", err)
            }
            if match {
                return false
            }
        }
        return true
    })
}

// Archive.set_time sets the modification time of all files in the archive to t.
export function (mutable a: &Archive).set_time(t: time::Time) {
    for i in 0..<a.files.length() {
        a.files[i].time = t
    }
}

// Archive.rename_go_mod renames the go.mod files in the archive to _go.mod,
// for use with the module form, which cannot contain other go.mod files.
export function (mutable a: &Archive).rename_go_mod() {
    for (i, f) in a.files {
        if strings::has_suffix(f.name, "/go.mod") {
            a.files[i].name = strings::trim_suffix(f.name, "go.mod") + "_go.mod"
        }
    }
}

function amatch(pattern: string, name: string) -> (boolean, Error) {
    let first_n = function(name: string, mutable n: integer) -> string {
        {
            let mutable i = 0
            while i < name.length() {
                if name[i] == '/' {
                    {
                        n -= 1
                        if n == 0 {
                            return name[..<i]
                        }
                    }
                }
                i += 1
            }
        }
        return name
    }
    let last_n = function(name: string, mutable n: integer) -> string {
        {
            let mutable i = name.length() - 1
            while i >= 0 {
                if name[i] == '/' {
                    {
                        n -= 1
                        if n == 0 {
                            return name[i + 1..]
                        }
                    }
                }
                i -= 1
            }
        }
        return name
    }
    {
        let (p, ok) = strings::cut_prefix(pattern, "**/")
        if ok {
            return path::match(p, last_n(name, 1 + strings::count(p, "/")))
        }
    }
    {
        let (p, ok) = strings::cut_suffix(pattern, "/**")
        if ok {
            return path::match(p, first_n(name, 1 + strings::count(p, "/")))
        }
    }
    return path::match(pattern, name)
}

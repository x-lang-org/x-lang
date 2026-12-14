// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/stat_unix.go
module os

import syscall
import unsafe as _

// File.stat returns the `FileInfo` structure describing file.
// If there is an error, it will be of type `&PathError`.
export function (mutable f: &File).stat() -> (FileInfo, Error) {
    if f == nil {
        return (nil, err_invalid)
    }
    let mutable fs = FileStat {}
    let err = f.file.pfd.fstat(&fs.sys_field)
    if err != nil {
        return (nil, f.wrap_err("stat", err))
    }
    fill_file_stat_from_sys(&fs, f.file.name)
    return (&fs, nil)
}

//go:linkname stat_nolog os.statNolog
// stat_nolog stats a file with no test logging.
function stat_nolog(name: string) -> (FileInfo, Error) {
    let mutable fs = FileStat {}
    let err = ignoring_eintr(function() -> Error {
        return syscall::stat(name, &fs.sys_field)
    })
    if err != nil {
        return (nil, &PathError { op: "stat", path: name, err: err })
    }
    fill_file_stat_from_sys(&fs, name)
    return (&fs, nil)
}

//go:linkname lstat_nolog os.lstatNolog
// lstat_nolog lstats a file with no test logging.
function lstat_nolog(name: string) -> (FileInfo, Error) {
    let mutable fs = FileStat {}
    let err = ignoring_eintr(function() -> Error {
        return syscall::lstat(name, &fs.sys_field)
    })
    if err != nil {
        return (nil, &PathError { op: "lstat", path: name, err: err })
    }
    fill_file_stat_from_sys(&fs, name)
    return (&fs, nil)
}

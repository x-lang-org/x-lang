// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/types_plan9.go
module os

import syscall
import time
import unsafe as _

// A fileStat is the implementation of FileInfo returned by Stat and Lstat.
struct FileStat {
    name_field: string,
    size_field: int64,
    mode_field: FileMode,
    mod_time_field: time::Time,
    sys_field: any,
}

export function (fs: &FileStat).size() -> int64 {
    return fs.size_field
}

export function (fs: &FileStat).mode() -> FileMode {
    return fs.mode_field
}

export function (fs: &FileStat).mod_time() -> time::Time {
    return fs.mod_time_field
}

export function (fs: &FileStat).sys() -> any {
    return fs.sys_field
}

//go:linkname same_file_inner os.sameFile
function same_file_inner(fs1: &FileStat, fs2: &FileStat) -> boolean {
    let a = assert_as<&syscall::Dir>(fs1.sys_field)
    let b = assert_as<&syscall::Dir>(fs2.sys_field)
    return a.qid.path == b.qid.path and a.type == b.type and a.dev == b.dev
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/format.go
module fs

import time

// format_file_info returns a formatted version of info for human readability.
// Implementations of `FileInfo` can call this from a String method.
// The output for a file named "hello.go", 100 bytes, mode 0o644, created
// January 1, 1970 at noon is
// -rw-r--r-- 100 1970-01-01 12:00:00 hello.go
export function format_file_info(info: FileInfo) -> string {
    let name = info.name()
    let mutable b = ([byte])::with_capacity(40 + name.length())
    b = b.extend(info.mode().string())
    b = b.appending(' ')
    let size = info.size()
    let mutable usize: uint64 = 0
    if size >= 0 {
        usize = size as uint64
    } else {
        b = b.appending('-')
        usize = (-size) as uint64
    }
    let mutable buf: [byte; 20] = ([byte; 20])::zero()
    let mutable i = buf.length() - 1
    while usize >= 10 {
        let q = usize / 10
        buf[i] = ('0' + usize - q * 10) as byte
        i -= 1
        usize = q
    }
    buf[i] = ('0' + usize) as byte
    b = b.extend(buf[i..])
    b = b.appending(' ')
    b = b.extend(info.mod_time().format(time::DATE_TIME))
    b = b.appending(' ')
    b = b.extend(name)
    if info.is_dir() {
        b = b.appending('/')
    }
    return b as string
}

// format_dir_entry returns a formatted version of dir for human readability.
// Implementations of `DirEntry` can call this from a String method.
// The outputs for a directory named subdir and a file named hello.go are:
// d subdir/
// - hello.go
export function format_dir_entry(dir: DirEntry) -> string {
    let name = dir.name()
    let mutable b = ([byte])::with_capacity(5 + name.length())
    let mutable mode = dir.type().string()
    mode = mode[..<mode.length() - 9]
    b = b.extend(mode)
    b = b.appending(' ')
    b = b.extend(name)
    if dir.is_dir() {
        b = b.appending('/')
    }
    return b as string
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/toolchain/path_windows.go
module toolchain

import io.fs
import os
import path.filepath
import strings
import sync
import cmd.go.internal.gover

let path_exts = sync::once_value(function() -> [string] {
    let x = os::getenv("PATHEXT")
    if x == "" {
        return [".com", ".exe", ".bat", ".cmd"]
    }
    let mutable exts: [string] = nil
    for e in strings::split_seq(strings::to_lower(x), ";") {
        if e == "" {
            continue
        }
        if e[0] != '.' {
            e = "." + e
        }
        exts = exts.appending(e)
    }
    return exts
})

// path_dirs returns the directories in the system search path.
function path_dirs() -> [string] {
    return filepath::split_list(os::getenv("PATH"))
}

// path_version returns the Go version implemented by the file
// described by de and info in directory dir.
// The analysis only uses the name itself; it does not run the program.
function path_version(dir: string, de: fs::DirEntry, info: fs::FileInfo) -> (string, boolean) {
    let (name, _, ok) = cut_ext(de.name(), path_exts())
    if not ok {
        return ("", false)
    }
    let v = gover::from_toolchain(name)
    if v == "" {
        return ("", false)
    }
    return (v, true)
}

// cut_ext looks for any of the known extensions at the end of file.
// If one is found, cutExt returns the file name with the extension trimmed,
// the extension itself, and true to signal that an extension was found.
// Otherwise cutExt returns file, "", false.
function cut_ext(file: string, exts: [string]) -> (string, string, boolean) {
    let i = strings::last_index(file, ".")
    if i < 0 {
        return (file, "", false)
    }
    for x in exts {
        if strings::equal_fold(file[i..], x) {
            return (file[..<i], file[i..], true)
        }
    }
    return (file, "", false)
}

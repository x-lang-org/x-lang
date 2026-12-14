// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/toolchain/path_plan9.go
module toolchain

import io.fs
import os
import path.filepath
import cmd.go.internal.gover

// path_dirs returns the directories in the system search path.
function path_dirs() -> [string] {
    return filepath::split_list(os::getenv("path"))
}

// path_version returns the Go version implemented by the file
// described by de and info in directory dir.
// The analysis only uses the name itself; it does not run the program.
function path_version(dir: string, de: fs::DirEntry, info: fs::FileInfo) -> (string, boolean) {
    let v = gover::from_toolchain(de.name())
    if v == "" or info.mode() & 0o111 == 0 {
        return ("", false)
    }
    return (v, true)
}

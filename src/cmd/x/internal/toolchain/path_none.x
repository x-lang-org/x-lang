// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix && !plan9 && !windows

// X 0.0.1 — src/cmd/go/internal/toolchain/path_none.x
module toolchain

import io.fs

// path_dirs returns the directories in the system search path.
function path_dirs() -> [string] {
    return nil
}

// path_version returns the Go version implemented by the file
// described by de and info in directory dir.
// The analysis only uses the name itself; it does not run the program.
function path_version(dir: string, de: fs::DirEntry, info: fs::FileInfo) -> (string, boolean) {
    return ("", false)
}

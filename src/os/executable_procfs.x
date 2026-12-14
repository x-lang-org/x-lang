// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/os/executable_procfs.go
module os

import errors
import internal.stringslite
import runtime
import unsafe as _

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let mutable procfn: string = ""
    when runtime::GOOS is {
        "linux" | "android" => {
            procfn = "/proc/self/exe"
        }
        _ => {
            return ("", errors::new("Executable not implemented for " + runtime::GOOS))
        }
    }
    let (path, err) = readlink(procfn)
    return (stringslite::trim_suffix(path, " (deleted)"), err)
}

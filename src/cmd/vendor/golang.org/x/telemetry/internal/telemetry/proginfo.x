// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/telemetry/proginfo.go
module telemetry

import go.version
import os
import path.filepath
import runtime.debug
import strings

// is_toolchain_program reports whether a program with the given path is a Go
// toolchain program.
export function is_toolchain_program(prog_path: string) -> boolean {
    return strings::has_prefix(prog_path, "cmd/")
}

// program_info extracts the go version, program package path, and program
// version to use for counter files.
// For programs in the Go toolchain, the program version will be the same as
// the Go version, and will typically be of the form "go1.2.3", not a semantic
// version of the form "v1.2.3". Go versions may also include spaces and
// special characters.
export function program_info(info: &debug::BuildInfo) -> (string, string, string) {
    let mutable go_vers: string = ""
    let mutable prog_path: string = ""
    let mutable prog_vers: string = ""
    go_vers = info.go_version
    if strings::contains(go_vers, "devel") or strings::contains(go_vers, "-") or not version::is_valid(go_vers) {
        go_vers = "devel"
    }
    prog_path = info.path
    if prog_path == "" {
        prog_path = strings::trim_suffix(filepath::base(os::args[0]), ".exe")
    }
    if is_toolchain_program(prog_path) {
        prog_vers = go_vers
    } else {
        prog_vers = info.main.version
        if strings::contains(prog_vers, "devel") or strings::count(prog_vers, "-") > 1 {
            prog_vers = "devel"
        }
    }
    return (go_vers, prog_path, prog_vers)
}

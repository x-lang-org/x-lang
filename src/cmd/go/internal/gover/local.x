// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/local.go
module gover

import internal.goversion
import runtime
import strconv

// test_version is initialized in the go command test binary
// to be $TESTGO_VERSION, to allow tests to override the
// go command's idea of its own version as returned by Local.
export let mutable test_version: string = ""

// local returns the local Go version, the one implemented by this go command.
export function local() -> string {
    let (v, _) = local_inner()
    return v
}

// local_toolchain returns the local toolchain name, the one implemented by this go command.
export function local_toolchain() -> string {
    let (_, t) = local_inner()
    return t
}

function local_inner() -> (string, string) {
    let mutable go_vers: string = ""
    let mutable tool_vers: string = ""
    tool_vers = runtime::version()
    if test_version != "" {
        tool_vers = test_version
    }
    go_vers = from_toolchain(tool_vers)
    if go_vers == "" {
        go_vers = "1." + strconv::itoa(goversion::VERSION)
        tool_vers = "go" + go_vers
    }
    return (go_vers, tool_vers)
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/toolchain.go
module gover

import cmd.go.internal.base
import context
import errors
import fmt
import strings

// from_toolchain returns the Go version for the named toolchain,
// derived from the name itself (not by running the toolchain).
// A toolchain is named "goVERSION".
// A suffix after the VERSION introduced by a -, space, or tab is removed.
// Examples:
// FromToolchain("go1.2.3") == "1.2.3"
// FromToolchain("go1.2.3-bigcorp") == "1.2.3"
// FromToolchain("invalid") == ""
export function from_toolchain(name: string) -> string {
    if strings::contains_any(name, "\\/") {
        return ""
    }
    let mutable v: string = ""
    if strings::has_prefix(name, "go") {
        v = name[2..]
    } else {
        return ""
    }
    {
        let i = strings::index_any(v, " \t-")
        if i >= 0 {
            v = v[..<i]
        }
    }
    if not is_valid(v) {
        return ""
    }
    return v
}

function maybe_toolchain_version(name: string) -> string {
    if is_valid(name) {
        return name
    }
    return from_toolchain(name)
}

// startup records the information that went into the startup-time version switch.
// It is initialized by switchGoToolchain.
export let mutable startup = struct { export gotoolchain: string, export auto_file: string, export auto_go_version: string, export auto_toolchain: string } {}

// A TooNewError explains that a module is too new for this version of Go.
export struct TooNewError {
    export what: string,
    export go_version: string,
    export toolchain: string,
}

export function (e: &TooNewError).error() -> string {
    let mutable explain: string = ""
    if startup.gotoolchain != "" and startup.gotoolchain != "auto" {
        explain = "; GOTOOLCHAIN=" + startup.gotoolchain
    }
    if startup.auto_file != "" and (startup.auto_go_version != "" or startup.auto_toolchain != "") {
        explain += fmt::sprintf("; %s sets ", base::short_path(startup.auto_file))
        if startup.auto_toolchain != "" {
            explain += "toolchain " + startup.auto_toolchain
        } else {
            explain += "go " + startup.auto_go_version
        }
    }
    return fmt::sprintf("%v requires go >= %v (running go %v%v)", e.what, e.go_version, local(), explain)
}

export let err_too_new = errors::new("module too new")

export function (e: &TooNewError).is(err: Error) -> boolean {
    return err == err_too_new
}

// A Switcher provides the ability to switch to a new toolchain in response to TooNewErrors.
// See [cmd/go/internal/toolchain.Switcher] for documentation.
export interface Switcher {
    function error(err: Error)
    function switch(ctx: context::Context)
}

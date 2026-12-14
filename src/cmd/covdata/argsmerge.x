// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/covdata/argsmerge.go
module main

import fmt
import slices
import strconv

struct Argvalues {
    osargs: [string],
    goos: string,
    goarch: string,
}

struct Argstate {
    state: Argvalues,
    initialized: boolean,
}

export function (mutable a: &Argstate).merge(state: Argvalues) {
    if not a.initialized {
        a.state = state
        a.initialized = true
        return
    }
    if not slices::equal(a.state.osargs, state.osargs) {
        a.state.osargs = nil
    }
    if state.goos != a.state.goos {
        a.state.goos = ""
    }
    if state.goarch != a.state.goarch {
        a.state.goarch = ""
    }
}

export function (a: &Argstate).args_summary() -> {string: string} {
    let mutable m = ({string: string})::new()
    if a.state.osargs.length() != 0 {
        m["argc"] = strconv::itoa(a.state.osargs.length())
        for (k, a) in a.state.osargs {
            m[fmt::sprintf("argv%d", k)] = a
        }
    }
    if a.state.goos != "" {
        m["GOOS"] = a.state.goos
    }
    if a.state.goarch != "" {
        m["GOARCH"] = a.state.goarch
    }
    return m
}

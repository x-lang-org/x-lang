// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/fips140.go
module fips140

import crypto.internal.fips140deps.godebug
import errors
import runtime

export let mutable enabled: boolean = false

let mutable debug: boolean = false

function init() {
    let v = godebug::value("#fips140")
    when v is {
        "on" | "only" => {
            enabled = true
        }
        "debug" => {
            enabled = true
            debug = true
        }
        "off" | "" => {
        }
        _ => {
            panic("fips140: unknown GODEBUG setting fips140=" + v)
        }
    }
}

// supported returns an error if FIPS 140-3 mode can't be enabled.
export function supported() -> Error {
    if PUREGO_ENABLED {
        return errors::new("FIPS 140-3 mode is incompatible with the purego build tag")
    }
    if ASAN_ENABLED {
        return errors::new("FIPS 140-3 mode is incompatible with ASAN")
    }
    when {
        runtime::GOARCH == "wasm" | runtime::GOOS == "windows" and runtime::GOARCH == "386" | runtime::GOOS == "openbsd" | runtime::GOOS == "aix" => {
            return errors::new("FIPS 140-3 mode is not supported on " + runtime::GOOS + "-" + runtime::GOARCH)
        }
    }
    if BORING_ENABLED {
        return errors::new("FIPS 140-3 mode is incompatible with GOEXPERIMENT=boringcrypto")
    }
    return nil
}

export function name() -> string {
    return "Go Cryptographic Module"
}

// version returns the formal version (such as "v1.0.0") if building against a
// frozen module with GOFIPS140. Otherwise, it returns "latest".
export function version() -> string {
    return "latest"
}

// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package impl is a registry of alternative implementations of cryptographic
// primitives, to allow selecting them for testing.

// Translated from go1.27.5 src/crypto/internal/impl/impl.go
module impl

import strings

struct Implementation {
    export package: string,
    export name: string,
    export available: boolean,
    export toggle: &boolean,
}

let mutable all_implementations: [Implementation] = nil

// register records an alternative implementation of a cryptographic primitive.
// The implementation might be available or not based on CPU support. If
// available is false, the implementation is unavailable and can't be tested on
// this machine. If available is true, it can be set to false to disable the
// implementation. If all alternative implementations but one are disabled, the
// remaining one must be used (i.e. disabling one implementation must not
// implicitly disable any other). Each package has an implicit base
// implementation that is selected when all alternatives are unavailable or
// disabled. pkg must be the package name, not path (e.g. "aes" not "crypto/aes").
export function register(pkg: string, name: string, available: &boolean) {
    if strings::contains(pkg, "/") {
        panic("impl: package name must not contain slashes")
    }
    all_implementations = all_implementations.appending(Implementation { package: pkg, name: name, available: *available, toggle: available })
}

// packages returns the list of all packages for which alternative
// implementations are registered.
export function packages() -> [string] {
    let mutable pkgs: [string] = nil
    let mutable seen = ({string: boolean})::new()
    for i in all_implementations {
        if not seen[i.package] {
            pkgs = pkgs.appending(i.package)
            seen[i.package] = true
        }
    }
    return pkgs
}

// list returns the names of all alternative implementations registered for the
// given package, whether available or not. The implicit base implementation is
// not included.
export function list(pkg: string) -> [string] {
    let mutable names: [string] = nil
    for i in all_implementations {
        if i.package == pkg {
            names = names.appending(i.name)
        }
    }
    return names
}

function available(pkg: string, name: string) -> boolean {
    for i in all_implementations {
        if i.package == pkg and i.name == name {
            return i.available
        }
    }
    panic("unknown implementation")
}

// select disables all implementations for the given package except the one
// with the given name. If name is empty, the base implementation is selected.
// It returns whether the selected implementation is available.
export function select(pkg: string, name: string) -> boolean {
    if name == "" {
        for i in all_implementations {
            if i.package == pkg {
                *i.toggle = false
            }
        }
        return true
    }
    if not available(pkg, name) {
        return false
    }
    for i in all_implementations {
        if i.package == pkg {
            *i.toggle = i.name == name
        }
    }
    return true
}

export function reset(pkg: string) {
    for i in all_implementations {
        if i.package == pkg {
            *i.toggle = i.available
            return
        }
    }
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test cases for symbol name mangling.

module main

import fmt
import strings

// Issue 58800:
// Instantiated function name may contain weird characters
// that confuse the external linker, so it needs to be
// mangled.
export struct S {
    export x: integer `parser:"|@@)"`,
}

//x:noinline
export function f<T>() {
}

export function p() {
    f<S>()
}

// Issue 62098: the name mangling code doesn't handle some string
// symbols correctly.
export function g(mutable id: string) -> Error {
    if strings::contains_any(id, "&$@;/:+,?\\{^}%`]\">[~<#|") {
        return fmt::errorf("invalid")
    }
    return nil
}

function main() {
}

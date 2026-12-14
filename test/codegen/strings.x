// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/strings.x
module codegen

import strings

export function count_runes(s: string) -> integer {
    return (s as [character]).length()
}

export function count_bytes(s: [byte]) -> integer {
    return (s as string).length()
}

export function to_byte_slice() -> [byte] {
    return "foo" as [byte]
}

export function convert_to_byte_slice(a: string, b: string, c: string) -> [byte] {
    return (a + b + c) as [byte]
}

// Loading from read-only symbols should get transformed into constants.
export function constant_load() {
    bsink = "012" as [byte]
    bsink = "012345" as [byte]
    bsink = "0123456789abcde" as [byte]
    bsink = "012345678" as [byte]
    bsink = "0123456789" as [byte]
    bsink = "0123456789ab" as [byte]
}

// self-equality is always true. See issue 60777.
export function equal_self(s: string) -> boolean {
    return s == s
}

export function not_equal_self(s: string) -> boolean {
    return s != s
}

let mutable bsink: [byte]

export function has_prefix3(s: string) -> boolean {
    return strings::has_prefix(s, "str")
}

export function has_prefix5(s: string) -> boolean {
    return strings::has_prefix(s, "strin")
}

export function has_prefix6(s: string) -> boolean {
    return strings::has_prefix(s, "string")
}

export function has_prefix7(s: string) -> boolean {
    return strings::has_prefix(s, "strings")
}

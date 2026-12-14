// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5704: Conversions of empty strings to byte
// or rune slices return empty but non-nil slices.

// X 0.0.1 — test/fixedbugs/issue5704.x
module main

type Mystring = string

type Mybytes = [byte]

type Myrunes = [character]

function check_bytes(s: [byte], arg: string) {
    if s.length() != 0 {
        panic("len(" + arg + ") != 0")
    }
    if s == nil {
        panic(arg + " == nil")
    }
}

function check_runes(s: [character], arg: string) {
    if s.length() != 0 {
        panic("len(" + arg + ") != 0")
    }
    if s == nil {
        panic(arg + " == nil")
    }
}

function main() {
    check_bytes("" as [byte], "[]byte(\"\")")
    check_bytes("" as Mystring as [byte], "[]byte(mystring(\"\"))")
    check_bytes("" as Mybytes, "mybytes(\"\")")
    check_bytes("" as Mystring as Mybytes, "mybytes(mystring(\"\"))")
    check_runes("" as [character], "[]rune(\"\")")
    check_runes("" as Mystring as [character], "[]rune(mystring(\"\"))")
    check_runes("" as Myrunes, "myrunes(\"\")")
    check_runes("" as Mystring as Myrunes, "myrunes(mystring(\"\"))")
}

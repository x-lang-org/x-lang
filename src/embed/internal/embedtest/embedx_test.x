// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/embed/internal/embedtest/embedx_test.go
module embedtest_test

import embed
import os
import testing

let global2 = global

let concurrency2 = concurrency

let glass2 = glass

let sbig2 = sbig

let bbig2 = bbig

//go:embed testdata/*.txt
let mutable global = embed::FS {}

//go:embed c*txt
let mutable concurrency: string = ""

//go:embed testdata/g*.txt
let mutable glass: [byte] = nil

//go:embed testdata/ascii.txt
let mutable sbig: string = ""

//go:embed testdata/ascii.txt
let mutable bbig: [byte] = nil

function test_files(mutable t: &testing::T, f: embed::FS, name: string, data: string) {
    t.common.helper()
    let (d, err) = f.read_file(name)
    if err != nil {
        t.common.error(err)
        return
    }
    if d as string != data {
        t.common.errorf("read %v = %q, want %q", name, d, data)
    }
}

function test_string(mutable t: &testing::T, s: string, name: string, data: string) {
    t.common.helper()
    if s != data {
        t.common.errorf("%v = %q, want %q", name, s, data)
    }
}

export function test_x_global(mutable t: &testing::T) {
    test_files(t, global, "testdata/hello.txt", "hello, world\n")
    test_string(t, concurrency, "concurrency", "Concurrency is not parallelism.\n")
    test_string(t, glass as string, "glass", "I can eat glass and it doesn't hurt me.\n")
    test_string(t, concurrency2, "concurrency2", "Concurrency is not parallelism.\n")
    test_string(t, glass2 as string, "glass2", "I can eat glass and it doesn't hurt me.\n")
    let (big, err) = os::read_file("testdata/ascii.txt")
    if err != nil {
        t.common.fatal(err)
    }
    test_string(t, sbig, "sbig", big as string)
    test_string(t, sbig2, "sbig2", big as string)
    test_string(t, bbig as string, "bbig", big as string)
    test_string(t, bbig2 as string, "bbig", big as string)
    if t.common.failed() {
        return
    }
    let mutable old = glass[0]
    glass[0] += 1
    if glass2[0] != glass[0] {
        t.common.fatalf("glass and glass2 do not share storage")
    }
    glass[0] = old
    old = bbig[0]
    bbig[0] += 1
    if bbig2[0] != bbig[0] {
        t.common.fatalf("bbig and bbig2 do not share storage")
    }
    bbig[0] = old
}

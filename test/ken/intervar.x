// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test interface assignment.

// X 0.0.1 — test/ken/intervar.x
module main

export interface Iputs {
    private function puts(s: string) -> string
}

export struct Print {
    whoami: integer,
    put: Iputs,
}

function (p: &Print).dop() -> string {
    let r = " print " + ((p.whoami + '0') as string)
    return r + p.put.puts("abc")
}

export struct Bio {
    whoami: integer,
    put: Iputs,
}

function (b: &Bio).puts(s: string) -> string {
    let r = " bio " + ((b.whoami + '0') as string)
    return r + b.put.puts(s)
}

export struct File {
    whoami: integer,
    put: Iputs,
}

function (f: &File).puts(s: string) -> string {
    return " file " + ((f.whoami + '0') as string) + " -- " + s
}

function main() {
    let mutable p = &Print {}
    let mutable b = &Bio {}
    let mutable f = &File {}
    p.whoami = 1
    p.put = b
    b.whoami = 2
    b.put = f
    f.whoami = 3
    let r = p.dop()
    let expected = " print 1 bio 2 file 3 -- abc"
    if r != expected {
        panic(r + " != " + expected)
    }
}

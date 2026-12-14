// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure that in code involving indexing, the bounds
// check always fails at the line number of the '[' token.

// X 0.0.1 — test/fixedbugs/issue29504.x
module main

import fmt
import runtime
import strings

export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
}

function main() {
    should_panic(function() {
        let a: [integer; 1] = ([integer; 1])::zero()
        sink = a[i]
    })
    should_panic(function() {
        let a: [integer; 3] = ([integer; 3])::zero()
        sink = a[i]
    })
    should_panic(function() {
        let a: [integer] = nil
        sink = a[i]
    })
    should_panic(function() {
        let mutable a: [integer; 1] = ([integer; 1])::zero()
        a[i] = 1
    })
    should_panic(function() {
        let mutable a: [integer; 3] = ([integer; 3])::zero()
        a[i] = 1
    })
    should_panic(function() {
        let mutable a: [integer] = nil
        a[i] = 1
    })
    should_panic(function() {
        let a: [T; 3] = ([T; 3])::zero()
        sink_t = a[i]
    })
    should_panic(function() {
        let a: [T] = nil
        sink_t = a[i]
    })
    should_panic(function() {
        let mutable a: [T; 3] = ([T; 3])::zero()
        a[i] = T {}
    })
    should_panic(function() {
        let mutable a: [T] = nil
        a[i] = T {}
    })
    should_panic(function() {
        let a: [integer; 3] = ([integer; 3])::zero()
        sink_s = a[i..]
    })
    should_panic(function() {
        let a: [integer] = nil
        sink_s = a[i..]
    })
    should_panic(function() {
        let a: [integer; 3] = ([integer; 3])::zero()
        sink_s = a[..<i]
    })
    should_panic(function() {
        let a: [integer] = nil
        sink_s = a[..<i]
    })
    should_panic(function() {
        let a: [T; 3] = ([T; 3])::zero()
        sink_st = a[i..]
    })
    should_panic(function() {
        let a: [T] = nil
        sink_st = a[i..]
    })
    should_panic(function() {
        let a: [T; 3] = ([T; 3])::zero()
        sink_st = a[..<i]
    })
    should_panic(function() {
        let a: [T] = nil
        sink_st = a[..<i]
    })
    should_panic(function() {
        let s = "foo"
        sink_b = s[i]
    })
    should_panic(function() {
        let s = "foo"
        sink_str = s[i..]
    })
    should_panic(function() {
        let s = "foo"
        sink_str = s[..<i]
    })
    if bad {
        panic("ERRORS")
    }
}

let i = 9

let mutable sink: integer

let mutable sink_s: [integer]

let mutable sink_t: T

let mutable sink_st: [T]

let mutable sink_b: byte

let mutable sink_str: string

let bad = false

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
        let pcs: [uintptr; 10] = ([uintptr; 10])::zero()
        let n = runtime::callers(1, pcs[..])
        let mutable iter = runtime::callers_frames(pcs[..<n])
        let mutable buf = ""
        loop {
            let (frame, more) = iter.next()
            buf += fmt::sprintf("%s:%d %s\n", frame.file, frame.line, frame.function)
            if not more {
                break
            }
        }
        if not strings::contains(buf, "999999") {
            fmt::printf("could not find marker line in traceback:\n%s\n", buf)
            bad = true
        }
    }()
    f()
}

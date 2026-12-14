// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous switch statements are detected by the compiler.
// Does not compile.

// X 0.0.1 — test/switch3.x
module main

export interface I {
    function m()
}

function bad() {
    let i: I = nil
    let s: string = ""
    when i is {
        s => {
        }
    }
    when s is {
        i => {
        }
    }
    let m: {integer: integer} = nil
    let m1: {integer: integer} = nil
    when m is {
        nil => {
        }
        m1 => {
        }
        _ => {
        }
    }
    let a: [integer] = nil
    let a1: [integer] = nil
    when a is {
        nil => {
        }
        a1 => {
        }
        _ => {
        }
    }
    let f: () -> unit = nil
    let f1: () -> unit = nil
    when f is {
        nil => {
        }
        f1 => {
        }
        _ => {
        }
    }
    let ar: [() -> unit; 4] = ([() -> unit; 4])::zero()
    let ar1: [() -> unit; 4] = ([() -> unit; 4])::zero()
    when ar is {
        ar1 => {
        }
        _ => {
        }
    }
    let st = struct { f: () -> unit } {}
    let st1 = struct { f: () -> unit } {}
    when st is {
        st1 => {
        }
    }
}

function good() {
    let i: any = nil
    let s: string = ""
    when i is {
        s => {
        }
    }
    when s is {
        i => {
        }
    }
}

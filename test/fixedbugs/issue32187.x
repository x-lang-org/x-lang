// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// short-circuiting interface-to-concrete comparisons
// will not miss panics

// X 0.0.1 — test/fixedbugs/issue32187.x
module main

import log
import strings

function main() {
    let x: any = nil
    let p: &integer = nil
    let s: [integer] = nil
    let l: &any = nil
    let r: [&integer] = nil
    let tests: [struct { name: string, err_str: string, f: () -> unit }] = [struct { name: string, err_str: string, f: () -> unit } { name: "switch case", err_str: "", f: function() {
        when x is {
            assert_as<&integer>(x) => {
            }
        }
    } }, struct { name: string, err_str: string, f: () -> unit } { name: "interface conversion", err_str: "", f: function() {
        _ = x == assert_as<Error>(x)
    } }, struct { name: string, err_str: string, f: () -> unit } { name: "type assertion", err_str: "", f: function() {
        _ = x == assert_as<&integer>(x)
    } }, struct { name: string, err_str: string, f: () -> unit } { name: "out of bounds", err_str: "", f: function() {
        _ = x == s[1]
    } }, struct { name: string, err_str: string, f: () -> unit } { name: "nil pointer dereference #1", err_str: "", f: function() {
        _ = x == *p
    } }, struct { name: string, err_str: string, f: () -> unit } { name: "nil pointer dereference #2", err_str: "", f: function() {
        _ = *l == r[0]
    } }, struct { name: string, err_str: string, f: () -> unit } { name: "nil pointer dereference #3", err_str: "", f: function() {
        _ = *l == r[0] as any
    } }]
    for tc in tests {
        test_func_should_panic(tc.name, tc.err_str, tc.f)
    }
}

function test_func_should_panic(name: string, want: string, f: () -> unit) {
    defer function() {
        let e = recover()
        if e == nil {
            log::fatalf("%s: comparison did not panic\n", name)
        }
        {
            let have = (assert_as<Error>(e)).error()
            if not strings::contains(have, want) {
                log::fatalf("%s: wrong panic message: have %q, want %q\n", name, have, want)
            }
        }
    }()
    f()
}

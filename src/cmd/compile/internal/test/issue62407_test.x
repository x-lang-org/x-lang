// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/test/issue62407_test.x
module test

import reflect
import testing

//x:noinline
function foo() -> string {
    return "foofoofoofoofoofo"
}

//x:noinline
function empty() -> string {
    return ""
}

export function test_concat_bytes(mutable t: &testing::T) {
    let empty_1 = empty()
    let s = foo()
    let tests: {string: struct { got: [byte], want: [byte] }} = {
        "two empty elements": struct { got: [byte], want: [byte] } { got: (empty_1 + empty_1) as [byte], want: ([byte])::with_length(0) },
        "two nonempty elements": struct { got: [byte], want: [byte] } { got: (s + s) as [byte], want: (foo() as [byte]).extend(foo()) },
        "one empty and one nonempty element": struct { got: [byte], want: [byte] } { got: (s + empty_1) as [byte], want: foo() as [byte] },
        "multiple empty elements": struct { got: [byte], want: [byte] } { got: (empty_1 + empty_1 + empty_1 + empty_1 + empty_1 + empty_1) as [byte], want: ([byte])::with_length(0) },
        "multiple nonempty elements": struct { got: [byte], want: [byte] } { got: ("1" + "2" + "3" + "4" + "5" + "6") as [byte], want: "123456" as [byte] },
    }
    for (name, test) in tests {
        if not reflect::deep_equal(test.got, test.want) {
            t.errorf("[%s] got: %s, want: %s", name, test.got, test.want)
        }
    }
}

export function test_concat_bytes_allocations(mutable t: &testing::T) {
    let empty_1 = empty()
    let s = foo()
    let tests: {string: struct { f: () -> [byte], allocs: float }} = {
        "two empty elements": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (empty_1 + empty_1) as [byte]
        }, allocs: 0 },
        "multiple empty elements": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (empty_1 + empty_1 + empty_1 + empty_1 + empty_1 + empty_1) as [byte]
        }, allocs: 0 },
        "two elements": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (s + s) as [byte]
        }, allocs: 1 },
        "three elements": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (s + s + s) as [byte]
        }, allocs: 1 },
        "four elements": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (s + s + s + s) as [byte]
        }, allocs: 1 },
        "five elements": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (s + s + s + s + s) as [byte]
        }, allocs: 1 },
        "one empty and one nonempty element": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (s + empty_1) as [byte]
        }, allocs: 1 },
        "two empty and two nonempty element": struct { f: () -> [byte], allocs: float } { f: function() -> [byte] {
            return (s + empty_1 + s + empty_1) as [byte]
        }, allocs: 1 },
    }
    for (name, test) in tests {
        let allocs = testing::allocs_per_run(100, function() {
            test.f()
        })
        if allocs != test.allocs {
            t.errorf("concatbytes [%s]: %v allocs, want %v", name, allocs, test.allocs)
        }
    }
}

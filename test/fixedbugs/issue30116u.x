// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure the text output for bounds check failures is as expected.

// X 0.0.1 — test/fixedbugs/issue30116u.x
module main

import fmt
import os
import runtime
import text.tabwriter

// Testing with length 3 slices, arrays, and strings.
// A large (>1<<32) value is included to test 32-bit platforms.
let indexes: [uint64] = [0, 2, 3, (1 << 32) - 1, (1 << 64) - 1]

let slices: [uint64] = [0, 3, 4, (1 << 32) - 1, (1 << 64) - 1]

let mutable w: &tabwriter::Writer

function main() {
    w = tabwriter::new_writer(os::stdout, 0, 0, 1, ' ', tabwriter::ALIGN_RIGHT)
    defer w.flush()
    do_index()
    do_slice()
    do_slice3()
}

function do_index() {
    let a = [1, 2, 3]
    for i in indexes {
        print_panic(fmt::sprintf("slice[%d]", i), function() {
            _ = a[i]
        })
    }
    let b = ([integer; 3]) { 1, 2, 3 }
    for i in indexes {
        print_panic(fmt::sprintf("array[%d]", i), function() {
            _ = b[i]
        })
    }
    let c = "123"
    for i in indexes {
        print_panic(fmt::sprintf("string[%d]", i), function() {
            _ = c[i]
        })
    }
}

function do_slice() {
    let a = [1, 2, 3]
    for i in slices {
        for j in slices {
            print_panic(fmt::sprintf("slice[%d:%d]", i, j), function() {
                _ = a[i..<j]
            })
        }
    }
    let b = ([integer; 3]) { 1, 2, 3 }
    for i in slices {
        for j in slices {
            print_panic(fmt::sprintf("array[%d:%d]", i, j), function() {
                _ = b[i..<j]
            })
        }
    }
    let c = "123"
    for i in slices {
        for j in slices {
            print_panic(fmt::sprintf("string[%d:%d]", i, j), function() {
                _ = c[i..<j]
            })
        }
    }
}

function do_slice3() {
    let a = [1, 2, 3]
    for i in slices {
        for j in slices {
            for k in slices {
                print_panic(fmt::sprintf("slice[%d:%d:%d]", i, j, k), function() {
                    _ = a[i..<j].with_max_capacity(k)
                })
            }
        }
    }
    let b = ([integer; 3]) { 1, 2, 3 }
    for i in slices {
        for j in slices {
            for k in slices {
                print_panic(fmt::sprintf("array[%d:%d:%d]", i, j, k), function() {
                    _ = b[i..<j].with_max_capacity(k)
                })
            }
        }
    }
}

function print_panic(msg: string, f: () -> unit) {
    defer function() {
        let mutable res = "no panic"
        {
            let e = recover()
            if e != nil {
                res = (assert_as<runtime::ErrorValue>(e)).error()
            }
        }
        fmt::fprintf(w, "%s\t %s\n", msg, res)
    }()
    f()
}

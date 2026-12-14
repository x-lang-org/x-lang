// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue72844.x
module main

//x:noinline
function nil_ptr_func() -> &[integer; 4] {
    return nil
}

let mutable nil_ptr_var: &[integer; 4]

function test_len1() {
    _ = (*nil_ptr_func()).length()
}

function test_len2() {
    _ = nil_ptr_func().length()
}

function test_len3() {
    _ = (*nil_ptr_var).length()
}

function test_len4() {
    _ = nil_ptr_var.length()
}

function test_range1() {
    for _ in 0..<(*nil_ptr_func()).length() {
    }
}

function test_range2() {
    for _ in 0..<nil_ptr_func().length() {
    }
}

function test_range3() {
    for _ in 0..<(*nil_ptr_var).length() {
    }
}

function test_range4() {
    for _ in 0..<nil_ptr_var.length() {
    }
}

function main() {
    should_panic(test_len1)
    should_not_panic(test_len2)
    should_not_panic(test_len3)
    should_not_panic(test_len4)
    should_panic(test_range1)
    should_not_panic(test_range2)
    should_not_panic(test_range3)
    should_not_panic(test_range4)
}

function should_panic(f: () -> unit) {
    defer function() {
        {
            let e = recover()
            if e == nil {
                panic("should have panicked")
            }
        }
    }()
    f()
}

function should_not_panic(f: () -> unit) {
    f()
}

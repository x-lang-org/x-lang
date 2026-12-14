// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5793: calling 2-arg builtin with multiple-result f() call expression gives
// spurious error.

// X 0.0.1 — test/fixedbugs/issue5793.x
module main

function complex_args() -> (float, float) {
    return (5, 7)
}

function append_args() -> ([string], string) {
    return (["foo"], "bar")
}

function append_multi_args() -> ([byte], byte, byte) {
    return (['a', 'b'], '1', '2')
}

function main() {
    {
        let c = complex(complex_args())
        if c != 5 + 7i {
            panic(c)
        }
    }
    {
        let s = append(append_args())
        if s.length() != 2 or s[0] != "foo" or s[1] != "bar" {
            panic(s)
        }
    }
    {
        let b = append(append_multi_args())
        if b.length() != 4 or b[0] != 'a' or b[1] != 'b' or b[2] != '1' or b[3] != '2' {
            panic(b)
        }
    }
}

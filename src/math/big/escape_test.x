// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/escape_test.go
module big

import internal.testenv
import math.rand
import os.exec
import strings
import testing
import unsafe as _

//go:linkname test_escape math/big.TestEscape
export function test_escape(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (out, err) = exec::command("go", "build", "-gcflags=-m").combined_output()
    if err != nil {
        t.fatalf("go build -gcflags=-m: %v\n%s", err, out)
    }
    for line in strings::lines(out as string) {
        if strings::contains(line, "natmul.go") and strings::contains(line, "Int") and strings::contains(line, "escapes") {
            t.error(strings::trim_space(line))
        }
    }
}

//go:linkname test_mul_alloc math/big.TestMulAlloc
export function test_mul_alloc(mutable t: &testing::T) {
    let r = rand::new(rand::new_source(1234))
    let sizes = [karatsuba_threshold / 2, karatsuba_threshold]
    for size in sizes {
        let x = rand_int(r, size as uint)
        let y = rand_int(r, size as uint)
        let mutable z = &Int { abs_field: Nat::with_length(2 * (size as uint)) }
        {
            let n = testing::allocs_per_run(10, function() {
                z.mul(x, y)
            })
            if n >= 1 {
                t.errorf("Mul(len %d, len %d) allocates %.2f objects", size, size, n)
            }
        }
    }
}

//go:linkname test_sqr_alloc math/big.TestSqrAlloc
export function test_sqr_alloc(mutable t: &testing::T) {
    let r = rand::new(rand::new_source(1234))
    let sizes = [basic_sqr_threshold / 2, basic_sqr_threshold, karatsuba_sqr_threshold]
    for size in sizes {
        let x = rand_int(r, size as uint)
        let mutable z = &Int { abs_field: Nat::with_length(2 * (size as uint)) }
        {
            let n = testing::allocs_per_run(10, function() {
                z.mul(x, x)
            })
            if n >= 1 {
                t.errorf("Mul(len %d with itself) allocates %.2f objects", size, n)
            }
        }
    }
}

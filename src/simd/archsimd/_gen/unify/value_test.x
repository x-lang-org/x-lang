// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/value_test.go
module unify

import reflect
import slices
import testing

export function example_closure_all_tuple() {
    let v = must_parse("\n- !sum [1, 2]\n- !sum [3, 4]\n")
    print_yaml(slices::collect(v.all()))
}

export function example_closure_all_def() {
    let v = must_parse("\na: !sum [1, 2]\nb: !sum [3, 4]\nc: 5\n")
    print_yaml(slices::collect(v.all()))
}

function check_decode<T>(mutable t: &testing::T, mutable got: &Value, mutable want: T) {
    let mutable got_t: T = T::zero()
    {
        let err = got.decode(&got_t)
        if err != nil {
            t.common.fatalf("Decode failed: %v", err)
        }
    }
    if not reflect::deep_equal(&got_t, &want) {
        t.common.fatalf("got:\n%s\nwant:\n%s", pretty_yaml(got_t), pretty_yaml(want))
    }
}

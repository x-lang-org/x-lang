// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// WARNING: Please avoid updating this file. If this file needs to be updated,
// then a new devirt.pprof file should be generated:
//
//	$ cd $GOROOT/src/cmd/compile/internal/test/testdata/pgo/devirtualize/
//	$ go mod init example.com/pgo/devirtualize
//	$ go test -bench=. -cpuprofile ./devirt.pprof

module devirt

import testing
import "example.com/pgo/devirtualize/mult.pkg"

export function benchmark_devirt_iface(mutable b: &testing::B) {
    let mutable a1: Add = Add {}
    let mutable a2: Sub = Sub {}
    let mutable m1: mult.Mult = nil
    let mutable m2: mult.NegMult = nil
    exercise_iface(b.n, a1, a2, m1, m2)
}

// Verify that devirtualization doesn't result in calls or side effects applying more than once.
export function test_devirt_iface(mutable t: &testing::T) {
    let mutable a1: Add = Add {}
    let mutable a2: Sub = Sub {}
    let mutable m1: mult.Mult = nil
    let mutable m2: mult.NegMult = nil
    {
        let mutable v = exercise_iface(10, a1, a2, m1, m2)
        if v != 1176 {
            t.errorf("ExerciseIface(10) got %d want 1176", v)
        }
    }
}

export function benchmark_devirt_func_concrete(mutable b: &testing::B) {
    exercise_func_concrete(b.n, add_fn, sub_fn, mult.mult_fn, mult.neg_mult_fn)
}

export function test_devirt_func_concrete(mutable t: &testing::T) {
    {
        let mutable v = exercise_func_concrete(10, add_fn, sub_fn, mult.mult_fn, mult.neg_mult_fn)
        if v != 1176 {
            t.errorf("ExerciseFuncConcrete(10) got %d want 1176", v)
        }
    }
}

export function benchmark_devirt_func_field(mutable b: &testing::B) {
    exercise_func_field(b.n, add_fn, sub_fn, mult.mult_fn, mult.neg_mult_fn)
}

export function test_devirt_func_field(mutable t: &testing::T) {
    {
        let mutable v = exercise_func_field(10, add_fn, sub_fn, mult.mult_fn, mult.neg_mult_fn)
        if v != 1176 {
            t.errorf("ExerciseFuncField(10) got %d want 1176", v)
        }
    }
}

export function benchmark_devirt_func_closure(mutable b: &testing::B) {
    exercise_func_closure(b.n, add_closure(), sub_closure(), mult.mult_closure(), mult.neg_mult_closure())
}

export function test_devirt_func_closure(mutable t: &testing::T) {
    {
        let mutable v = exercise_func_closure(10, add_closure(), sub_closure(), mult.mult_closure(), mult.neg_mult_closure())
        if v != 1176 {
            t.errorf("ExerciseFuncClosure(10) got %d want 1176", v)
        }
    }
}

export function benchmark_devirt_iface_zero_weight(mutable t: &testing::B) {
    exercise_iface_zero_weight()
}

export function test_devirt_iface_zero_weight(mutable t: &testing::T) {
    exercise_iface_zero_weight()
}

export function benchmark_devirt_indir_call_zero_weight(mutable t: &testing::B) {
    exercise_indir_call_zero_weight()
}

export function test_devirt_indir_call_zero_weight(mutable t: &testing::T) {
    exercise_indir_call_zero_weight()
}

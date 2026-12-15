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

import fmt
import "example.com/pgo/devirtualize/mult.pkg"

let mutable sink: integer

export interface Adder {
    function add(a: integer, b: integer) -> integer
}

export struct Add {
}

export function (mutable self_recv: Add).add(mutable a: integer, mutable b: integer) -> integer {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return a + b
}

export struct Sub {
}

export function (mutable self_recv: Sub).add(mutable a: integer, mutable b: integer) -> integer {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return a - b
}

// ExerciseIface calls mostly a1 and m1.
//
//x:noinline
export function exercise_iface(mutable iter: integer, mutable a1: Adder, mutable a2: Adder, mutable m1: mult.Multiplier, mutable m2: mult.Multiplier) -> integer {
    let mutable selecti = 0
    let mutable selecta = function(mutable goti: integer) -> Adder {
        if goti != selecti {
            panic(fmt::sprintf("selectA not called once per iteration; got i %d want %d", goti, selecti))
        }
        selecti += 1
        if (goti % 10) == 0 {
            return a2
        }
        return a1
    }
    let mutable onei = 0
    let mutable one = function(mutable goti_1: integer) -> integer {
        if goti_1 != onei {
            panic(fmt::sprintf("one not called once per iteration; got i %d want %d", goti_1, onei))
        }
        onei += 1
        if selecti != onei {
            panic(fmt::sprintf("selectA not called before not called before one; got i %d want %d", selecti, onei))
        }
        return 1
    }
    let mutable val = 0
    {
        let mutable i = 0
        while i < iter {
            let mutable m = m1
            if (i % 10) == 0 {
                m = m2
            }
            val += m.multiply(42, selecta(i).add(one(i), 2))
            i += 1
        }
    }
    return val
}

export type AddFunc = (integer, integer) -> integer

export function add_fn(mutable a: integer, mutable b: integer) -> integer {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return a + b
}

export function sub_fn(mutable a: integer, mutable b: integer) -> integer {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return a - b
}

// ExerciseFuncConcrete calls mostly a1 and m1.
//
//x:noinline
export function exercise_func_concrete(mutable iter: integer, mutable a1: AddFunc, mutable a2: AddFunc, mutable m1: mult.MultFunc, mutable m2: mult.MultFunc) -> integer {
    let mutable selecti = 0
    let mutable selecta = function(mutable goti: integer) -> AddFunc {
        if goti != selecti {
            panic(fmt::sprintf("selectA not called once per iteration; got i %d want %d", goti, selecti))
        }
        selecti += 1
        if (goti % 10) == 0 {
            return a2
        }
        return a1
    }
    let mutable onei = 0
    let mutable one = function(mutable goti_1: integer) -> integer {
        if goti_1 != onei {
            panic(fmt::sprintf("one not called once per iteration; got i %d want %d", goti_1, onei))
        }
        onei += 1
        if selecti != onei {
            panic(fmt::sprintf("selectA not called before not called before one; got i %d want %d", selecti, onei))
        }
        return 1
    }
    let mutable val = 0
    {
        let mutable i = 0
        while i < iter {
            let mutable m = m1
            if (i % 10) == 0 {
                m = m2
            }
            val += (m(42, (selecta(i)(one(i), 2) as int64)) as integer)
            i += 1
        }
    }
    return val
}

// ExerciseFuncField calls mostly a1 and m1.
//
// This is a simplified version of ExerciseFuncConcrete, but accessing the
// function values via a struct field.
//
//x:noinline
export function exercise_func_field(mutable iter: integer, mutable a1: AddFunc, mutable a2: AddFunc, mutable m1: mult.MultFunc, mutable m2: mult.MultFunc) -> integer {
    let mutable ops = struct { a: AddFunc, m: mult.MultFunc } {}
    let mutable val = 0
    {
        let mutable i = 0
        while i < iter {
            ops.a = a1
            ops.m = m1
            if (i % 10) == 0 {
                ops.a = a2
                ops.m = m2
            }
            val += (ops.m(42, (ops.a(1, 2) as int64)) as integer)
            i += 1
        }
    }
    return val
}

//x:noinline
export function add_closure() -> AddFunc {
    let mutable a: Add = Add {}
    return a.add
}

//x:noinline
export function sub_closure() -> AddFunc {
    let mutable s: Sub = Sub {}
    return s.add
}

// ExerciseFuncClosure calls mostly a1 and m1.
//
// This is a simplified version of ExerciseFuncConcrete, but we need two
// distinct call sites to test two different types of function values.
//
//x:noinline
export function exercise_func_closure(mutable iter: integer, mutable a1: AddFunc, mutable a2: AddFunc, mutable m1: mult.MultFunc, mutable m2: mult.MultFunc) -> integer {
    let mutable val = 0
    {
        let mutable i = 0
        while i < iter {
            let mutable a = a1
            let mutable m = m1
            if (i % 10) == 0 {
                a = a2
                m = m2
            }
            val += (m(42, (a(1, 2) as int64)) as integer)
            i += 1
        }
    }
    return val
}

//x:noinline
export function iface_zero_weight(mutable a: &Add, mutable b: Adder) -> boolean {
    return a.add(1, 2) == b.add(3, 4)
}

// ExerciseIfaceZeroWeight never calls IfaceZeroWeight, so the callee
// is not expected to appear in the profile.
//
//x:noinline
export function exercise_iface_zero_weight() {
    if false {
        let mutable a = &Add {}
        let mutable b = &Sub {}
        iface_zero_weight(a, b)
    }
}

export function direct_call() -> boolean {
    return true
}

export function indirect_call() -> boolean {
    return false
}

//x:noinline
export function indir_call_zero_weight(mutable indirect_call_1: () -> boolean) -> boolean {
    return direct_call() and indirect_call_1()
}

// ExerciseIndirCallZeroWeight never calls IndirCallZeroWeight, so the
// callee is not expected to appear in the profile.
//
//x:noinline
export function exercise_indir_call_zero_weight() {
    if false {
        indir_call_zero_weight(indirect_call)
    }
}

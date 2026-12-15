// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// DO NOT EDIT (use 'go test -v -update-expected' instead.)
// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt
// for more information on the format of this file.
// <endfilepreamble>

module returns1

import unsafe

// returns.go T_simple_allocmem 21 0 1
// ResultFlags
//   0 ResultIsAllocatedMem
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[2]}
// <endcallsites>
// <endfuncpreamble>
export function t_simple_allocmem() -> &Bar {
    return &Bar {}
}

// returns.go T_allocmem_two_returns 34 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// ResultFlags
//   0 ResultIsAllocatedMem
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[2]}
// <endcallsites>
// <endfuncpreamble>
export function t_allocmem_two_returns(mutable x: integer) -> &Bar {
    if x < 0 {
        return &Bar {}
    } else {
        return &Bar { x: 2 }
    }
}

// returns.go T_allocmem_three_returns 52 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// ResultFlags
//   0 ResultIsAllocatedMem
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[2]}
// <endcallsites>
// <endfuncpreamble>
export function t_allocmem_three_returns(mutable x: integer) -> [&Bar] {
    when x is {
        10 | 11 | 12 => {
            return ([&Bar])::with_length(10)
        }
        13 => {
            {
                return ([&Bar]) { &Bar { x: 15 } }
            }
        }
        15 => {
            return ([&Bar]) { &Bar { x: 15 } }
        }
    }
    return ([&Bar])::with_capacity(10)
}

// returns.go T_return_nil 72 0 1
// ResultFlags
//   0 ResultAlwaysSameConstant
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[8]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_nil() -> &Bar {
    return nil
}

// returns.go T_multi_return_nil 84 0 1
// ResultFlags
//   0 ResultAlwaysSameConstant
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[8]}
// <endcallsites>
// <endfuncpreamble>
export function t_multi_return_nil(mutable x: boolean, mutable y: boolean) -> &Bar {
    if x and y {
        return nil
    }
    return nil
}

// returns.go T_multi_return_nil_anomaly 98 0 1
// ResultFlags
//   0 ResultIsConcreteTypeConvertedToInterface
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[4]}
// <endcallsites>
// <endfuncpreamble>
export function t_multi_return_nil_anomaly(mutable x: boolean, mutable y: boolean) -> Itf {
    if x and y {
        let mutable qnil: &Q = nil
        return qnil
    }
    let mutable barnil: &Bar = nil
    return barnil
}

// returns.go T_multi_return_some_nil 112 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_multi_return_some_nil(mutable x: boolean, mutable y: boolean) -> &Bar {
    if x and y {
        return nil
    } else {
        return &gb
    }
}

// returns.go T_mixed_returns 127 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_mixed_returns(mutable x: integer) -> &Bar {
    if x < 0 {
        return &Bar {}
    } else {
        return &gb
    }
}

// returns.go T_mixed_returns_slice 143 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_mixed_returns_slice(mutable x: integer) -> [&Bar] {
    when x is {
        10 | 11 | 12 => {
            return ([&Bar])::with_length(10)
        }
        13 => {
            {
                return ([&Bar]) { &Bar { x: 15 } }
            }
        }
        15 => {
            return ([&Bar]) { &Bar { x: 15 } }
        }
    }
    let mutable ba = ([&Bar; 2]) { &gb, &gb }
    return ba[..]
}

// returns.go T_maps_and_channels 167 0 1
// ResultFlags
//   0 ResultNoInfo
//   1 ResultNoInfo
//   2 ResultNoInfo
//   3 ResultAlwaysSameConstant
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[0,0,0,8]}
// <endcallsites>
// <endfuncpreamble>
export function t_maps_and_channels(mutable x: integer, mutable b: boolean) -> (boolean, {integer: integer}, Channel<boolean>, unsafe::Pointer) {
    return (b, ({integer: integer})::new(), Channel<boolean>::new(), nil)
}

// returns.go T_assignment_to_named_returns 179 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[0,0]}
// <endcallsites>
// <endfuncpreamble>
export function t_assignment_to_named_returns(mutable x: integer) -> (&uint64, &uint64) {
    let mutable r1: &uint64 = nil
    let mutable r2: &uint64 = nil
    r1 = new(uint64)
    if x < 1 {
        *r1 = 2
    }
    r2 = new(uint64)
    return (r1, r2)
}

// returns.go T_named_returns_but_return_explicit_values 199 0 1
// ParamFlags
//   0 ParamFeedsIfOrSwitch
// ResultFlags
//   0 ResultIsAllocatedMem
//   1 ResultIsAllocatedMem
// <endpropsdump>
// {"Flags":0,"ParamFlags":[32],"ResultFlags":[2,2]}
// <endcallsites>
// <endfuncpreamble>
export function t_named_returns_but_return_explicit_values(mutable x: integer) -> (&uint64, &uint64) {
    let mutable rx1 = new(uint64)
    if x < 1 {
        *rx1 = 2
    }
    let mutable rx2 = new(uint64)
    return (rx1, rx2)
}

// returns.go T_return_concrete_type_to_itf 216 0 1
// ResultFlags
//   0 ResultIsConcreteTypeConvertedToInterface
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[4]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_concrete_type_to_itf(mutable x: integer, mutable y: integer) -> Itf {
    return &Bar {}
}

// returns.go T_return_concrete_type_to_itfwith_copy 227 0 1
// ResultFlags
//   0 ResultIsConcreteTypeConvertedToInterface
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[4]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_concrete_type_to_itfwith_copy(mutable x: integer, mutable y: integer) -> Itf {
    let mutable b = &Bar {}
    println("whee")
    return b
}

// returns.go T_return_concrete_type_to_itf_mixed 238 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0,0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_concrete_type_to_itf_mixed(mutable x: integer, mutable y: integer) -> Itf {
    if x < y {
        let mutable b = &Bar {}
        return b
    }
    return nil
}

// returns.go T_return_same_func 253 0 1
// ResultFlags
//   0 ResultAlwaysSameInlinableFunc
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[32]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_same_func() -> (integer) -> integer {
    if g < 10 {
        return foo
    } else {
        return foo
    }
}

// returns.go T_return_different_funcs 266 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_different_funcs() -> (integer) -> integer {
    if g != 10 {
        return foo
    } else {
        return bar
    }
}

// returns.go T_return_same_closure 286 0 1
// ResultFlags
//   0 ResultAlwaysSameInlinableFunc
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[32]}
// <endcallsites>
// <endfuncpreamble>
// returns.go T_return_same_closure.func1 287 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_same_closure() -> (integer) -> integer {
    let mutable p = function(mutable q: integer) -> integer {
        return q
    }
    if g < 10 {
        return p
    } else {
        return p
    }
}

// returns.go T_return_different_closures 312 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
// returns.go T_return_different_closures.func1 313 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// <endcallsites>
// <endfuncpreamble>
// returns.go T_return_different_closures.func2 317 0 1
// ResultFlags
//   0 ResultAlwaysSameConstant
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[8]}
// <endcallsites>
// <endfuncpreamble>
export function t_return_different_closures() -> (integer) -> integer {
    let mutable p = function(mutable q: integer) -> integer {
        return q
    }
    if g < 10 {
        return p
    } else {
        return function(mutable q_1: integer) -> integer {
            return 101
        }
    }
}

// returns.go T_return_noninlinable 339 0 1
// ResultFlags
//   0 ResultAlwaysSameFunc
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[16]}
// <endcallsites>
// <endfuncpreamble>
// returns.go T_return_noninlinable.func1 340 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":[0],"ResultFlags":[0]}
// callsite: returns.go:343:4|0 flagstr "" flagval 0 score 4 mask 0 maskstr ""
// <endcallsites>
// <endfuncpreamble>
// returns.go T_return_noninlinable.func1.1 341 0 1
// <endpropsdump>
// {"Flags":0,"ParamFlags":null,"ResultFlags":null}
// <endcallsites>
// <endfuncpreamble>
export function t_return_noninlinable(mutable x: integer) -> (integer) -> integer {
    let mutable noti = function(mutable q: integer) -> integer {
        defer function() {
            println(q + x)
        }()
        return q
    }
    return noti
}

export struct Bar {
    x: integer,
    y: string,
}

export function (mutable b: &Bar).plark() {
}

export type Q = integer

export function (mutable q: &Q).plark() {
}

function foo(mutable x: integer) -> integer {
    return x
}

function bar(mutable x: integer) -> integer {
    return -x
}

export let mutable g: integer

export let mutable gb: Bar

export interface Itf {
    function plark()
}
